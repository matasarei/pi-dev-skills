#!/usr/bin/env bash
# The README and docs/ against the mechanics they describe — run it from anywhere:
#
#   bash evals/docs/readme.sh
#
# Rationale lives in the README and docs/, not in the prompts, so a mechanism they
# do not mention is one a reader does not know exists. Each token below is a thing
# the skills rely on; one of the pages has to name it. Links between the pages have
# to lead somewhere, down to the heading.
#
# Exits 0 when it does, 1 otherwise, naming each gap.

set -u

root="$(cd "$(dirname "$0")/../.." && pwd)"
readme="$root/README.md"
[ -f "$readme" ] || { printf 'no README.md at %s\n' "$readme" >&2; exit 1; }

# Every page as one text: a token may be on any of them.
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
pages="$work/pages.md"
cat "$readme" "$root"/docs/*.md > "$pages" || exit 1

fails=0
note() { printf 'FAIL  %s\n' "$1"; fails=$((fails + 1)); }

for token in \
  '/dev-fix' \
  '/dev-pr' \
  '/dev-plan-manual' \
  '**Mode:** manual' \
  'contextTokens' \
  'DEV_SKILLS_CONTEXT' \
  'step-budget.sh' \
  'plan-check.sh' \
  'task-step.sh' \
  'plan-input.sh' \
  'steps.awk' \
  'pi/guard.js' \
  'evals/run-all.sh' \
  'evals/guard/cases.sh' \
  'evals/skills/size.sh' \
  'learned.md' \
  '/new' \
  'step/<slug>-<n>' \
  'Depends on #' \
  'http-check.sh' \
  'test.sh' \
  'TEST PASS' \
  'test.sh --red' \
  'RED PROVEN' \
  'only on the branch it was recorded on' \
  'tick.sh' \
  'branch.sh' \
  'DEV_SKILLS_QUEUE_CAP' \
  'Supported Stacks' \
  'Adding a stack' \
  'go.mod' \
  'Cargo.toml' \
  'What each window buys' \
  'contextWindow' \
  'models.example.json' \
  'httpIdleTimeoutMs' \
  'pi/commands.js' \
  'pi/expand.js' \
  'pi/edit.js' \
  'step-start.sh' \
  '3 or fewer different calls' \
  'fails validation' \
  'pi/runaway.js' \
  'pi/cut-off.js' \
  'evals/pi/live-loop.sh' \
  'evals/pi/edit.sh' \
  'verify-clean.sh' \
  'test-open.sh' \
  'TEST OPEN' \
  'Without CI, or without GitHub' \
  'ci+container' \
  'compare-url' \
  '5,000 bytes'
do
  grep -qF -- "$token" "$pages" || note "neither README nor docs/ mentions $token"
done

# Claims that are no longer true must be gone.
# A hard-coded suite count goes stale on the next pull request that adds one,
# and it goes stale silently: two branches that both say "20" merge without a
# conflict while the real number is 22. run-all.sh prints the count; the docs
# should not also claim it.
grep -qE '(all|execute all) [0-9]+ (test )?suites' "$pages" && note 'README or docs/ hard-codes a suite count; run-all.sh prints it'
agents="$root/AGENTS.md"
[ -f "$agents" ] && grep -qE 'all [0-9]+ suites' "$agents" && note 'AGENTS.md hard-codes a suite count'
grep -q 'seven `dev-` commands' "$pages" && note 'README still counts seven commands'
grep -q 'Six of the eight skills' "$pages" && note 'README still counts eight skills; dev-plan-manual makes nine'
grep -q 'REVIEW.md' "$pages" && note 'README still names REVIEW.md at the root'

# The README starts Pi on one model and shows one entry: the same model, with the settings
# models.example.json holds. And every model there is recommended under the ID it has there.
# A function, because bash 3.2 on macOS can't parse this heredoc inside $( ).
model_problems() {
  node - "$pages" "$root/models.example.json" <<'JS'
const fs = require("fs")
const [readme, example] = process.argv.slice(2).map((f) => fs.readFileSync(f, "utf8"))
const models = JSON.parse(example).providers.lmstudio.models
const started = readme.match(/^pi --model lmstudio\/(\S+)$/m)?.[1]
const shown = JSON.parse(readme.match(/```json\n(\{\n {2}"id":[\s\S]*?)```/)?.[1] ?? "{}")
if (!started || started !== shown.id) console.log(`README starts Pi on ${started}, but shows the entry of ${shown.id}`)
const same = models.find((m) => m.id === shown.id)
if (JSON.stringify(same) !== JSON.stringify(shown)) console.log(`README's entry for ${shown.id} differs from models.example.json`)
const section = readme.split("## Recommended Models")[1]?.split("\n## ")[0] ?? ""
const ids = [...section.matchAll(/^\d+\. .*?\(`([^`]+)`\)/gm)].map((m) => m[1]).join(", ")
const held = models.map((m) => m.id).join(", ")
if (ids !== held) console.log(`README recommends ${ids}; models.example.json has ${held}`)
// The table in docs/configuration.md, in units of 1024: 12288 is "12k".
const rows = models.map((m) => `| ${m.name} | ${m.contextWindow / 1024}k | ${m.maxTokens / 1024}k |`)
for (const row of rows) if (!readme.includes(row)) console.log(`docs/configuration.md has no row "${row}", as models.example.json has it`)
JS
}
problems="$(model_problems)" || note 'the model checks did not run to the end'
while IFS= read -r problem; do [ -z "$problem" ] || note "$problem"; done <<EOF
$problems
EOF

# .tasks/ is git-ignored, so a file named in it is one no reader has. csv-export.md is the
# example a reader types.
dead="$(grep -oE '\.tasks/[a-z0-9-]+\.md' "$pages" | grep -vxF '.tasks/csv-export.md' | sort -u | tr '\n' ' ')"
[ -z "$dead" ] || note "README or docs/ points at git-ignored files: $dead"

# Relative links, and the headings they name, by GitHub's rule for a heading's anchor.
broken_links() {
  node - "$root" <<'JS'
const fs = require("fs"), path = require("path")
const root = process.argv[2]
const text = (f) => fs.readFileSync(f, "utf8").replace(/```[\s\S]*?```/g, "")
const anchors = (f) => [...text(f).matchAll(/^#+ (.+)$/gm)].map((m) => m[1].toLowerCase().replace(/[^\p{L}\p{N} _-]/gu, "").replace(/ /g, "-"))
const pages = ["README.md", "CONTRIBUTING.md", ...fs.readdirSync(path.join(root, "docs")).filter((f) => f.endsWith(".md")).map((f) => `docs/${f}`)]
for (const page of pages) {
  const from = path.join(root, page)
  for (const [, link] of text(from).matchAll(/\]\(([^)\s]+)\)/g)) {
    if (/^[a-z]+:/.test(link)) continue
    const [file, anchor] = link.split("#")
    const to = file ? path.resolve(path.dirname(from), file) : from
    if (!fs.existsSync(to)) console.log(`${page} links to ${link}, which is not there`)
    else if (anchor && !anchors(to).includes(anchor)) console.log(`${page} links to ${link}, and there is no such heading`)
  }
}
JS
}
problems="$(broken_links)" || note 'the link check did not run to the end'
while IFS= read -r problem; do [ -z "$problem" ] || note "$problem"; done <<EOF
$problems
EOF

if [ "$fails" -eq 0 ]; then
  printf 'readme: describes every mechanic the skills rely on\n'
else
  printf 'readme: %s gap(s)\n' "$fails" >&2
fi
exit $((fails > 0))
