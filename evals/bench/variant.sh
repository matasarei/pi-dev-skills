#!/usr/bin/env bash
# The Pi config each bench variant runs with — run it from anywhere:
#
#   bash evals/bench/variant.sh
#
# A comparison is only as good as what differs between its arms, so this asserts
# exactly that: the sampling, whether the skills load, and stock's instructions,
# with the model's window and limits the same in all three, and the folder it
# reads from left as it was. Needs node, not Pi or a model.
#
# Exits 0 when every case holds, 1 otherwise, naming each failure.

set -u

root="$(cd "$(dirname "$0")/../.." && pwd)"
script="$root/bench/space-city/variant.mjs"
command -v node >/dev/null 2>&1 || { printf 'variant: node is required — not installed\n' >&2; exit 1; }
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
fails=0
note() { printf 'FAIL  %s\n' "$1"; fails=$((fails + 1)); }

from="$work/from"; mkdir -p "$from/bin"
cat > "$from/models.json" <<'JSON'
{"providers":{"lmstudio":{"baseUrl":"http://127.0.0.1:1234/v1","api":"openai-completions","apiKey":"x","models":[
  {"id":"m","contextWindow":131072,"maxTokens":12288,"samplingParams":{"temperature":0.2,"min_p":0.1},"samplingParamsByThinkingLevel":{"off":{"temperature":1}}},
  {"id":"other","contextWindow":1}]},"cloud":{"apiKey":"secret"}}}
JSON
printf '{"packages":["../elsewhere"],"httpIdleTimeoutMs":1200000,"theme":"x"}\n' > "$from/settings.json"
printf '{"cloud":"secret"}\n' > "$from/auth.json"
before="$(cat "$from"/*.json)"

make() { PI_CODING_AGENT_DIR="$from" node "$script" "$1" "${2:-m}" "$root" "$work/$1"; }
get() { node -e 'const d = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")); console.log(JSON.stringify(eval("d." + process.argv[2])))' "$work/$1/$2.json" "$3"; }
want() { local got; got="$(get "$1" "$2" "$3")"; [ "$got" = "$4" ] || note "$1: $2.json $3 is $got, want $4"; }

greedy='{"temperature":0,"reasoning_effort":"none"}'
suggested='{"temperature":0.7,"top_p":0.95,"top_k":20,"reasoning_effort":"none"}'
for v in current sampling stock; do
  meta="$(make "$v")" || note "$v: exit $?"
  if [ "$v" = sampling ]; then s="$suggested"; else s="$greedy"; fi
  if [ "$v" = stock ]; then p='[]'; else p="[\"$root\"]"; fi
  want "$v" models 'providers.lmstudio.models[0].samplingParams' "$s"
  want "$v" models 'providers.lmstudio.models.length' 1
  want "$v" models 'providers.lmstudio.models[0].maxTokens' 12288
  want "$v" models 'providers.lmstudio.models[0].contextWindow' 131072
  want "$v" settings packages "$p"
  want "$v" settings httpIdleTimeoutMs 1200000
  grep -q 'ByThinkingLevel' "$work/$v/models.json" && note "$v: a per-level sampling override survived"
  grep -rq secret "$work/$v"/*.json && note "$v: another provider's key was copied"
  [ -d "$work/$v/bin" ] || note "$v: no bin, so Pi would download its search tools"
  # meta.env is sourced by score.sh: the sampling has to survive that.
  # shellcheck disable=SC2016
  got="$(bash -c 'eval "$1"; printf "%s %s" "$variant" "$sampling"' _ "$meta")"
  [ "$got" = "$v $s" ] || note "$v: meta.env lines read back as '$got'"
done
[ -s "$work/stock/AGENTS.md" ] || note 'stock: no AGENTS.md'
[ -e "$work/current/AGENTS.md" ] || [ -e "$work/sampling/AGENTS.md" ] && note 'a variant with the skills got the stock AGENTS.md'
[ "$(cat "$from"/*.json)" = "$before" ] || note 'the folder it reads from was changed'

make nonsense >/dev/null 2>&1; [ $? -eq 2 ] || note 'an unknown variant is not refused'
make toString >/dev/null 2>&1; [ $? -eq 2 ] || note 'an inherited name is taken for a variant'
make current absent >/dev/null 2>&1; [ $? -eq 1 ] || note 'a model that is not configured is not refused'

if [ "$fails" -gt 0 ]; then
  printf 'variant: %s failure(s)\n' "$fails"
  exit 1
fi
printf 'variant: the three differ in sampling, skills and instructions, and nothing else\n'
