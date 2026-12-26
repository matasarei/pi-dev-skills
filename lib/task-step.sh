#!/usr/bin/env bash
# One step of a task file, with what a builder needs around it.
#
# /dev-implement is handed exactly the step it is on — not the whole plan, which
# a small model reads once and then builds whichever step it remembers. Steps
# are numbered "N. [ ] title" under "## Steps" and ticked to "N. [x] title —
# what landed"; the lines indented under a step (Create:, Modify:, Test:,
# Check:, Budget:) travel with it. What counts as a step is lib/steps.awk.
#
#   task-step.sh <task-file> [--next|--continue]   the first unticked step (also with no mode at all)
#   task-step.sh <task-file> <n> | --step <n>       step n, ticked or not
#   task-step.sh <task-file> --count       "k of N done"
#   task-step.sh <task-file> --paths <n>   the Create:/Modify:/Test: paths of step n, one per line
#
# A step is printed as: the title line, the Type line, ## Acceptance criteria,
# ## Do not touch, then "## Step n of N (k done)" and the step's block, the titles of
# the later steps under "### Not now", and under "### Commands" the step's Check: (as a
# test.sh call when it is a scoped test) and the type check as they run in this project. The arguments are what /dev-implement's $ARGUMENTS carries, verbatim.
# Exit 0; 3 when the file has no steps at all; 4 on --next when every step is
# ticked (prints "PLAN DONE — N of N steps ticked"); 64 usage; 66 no such file or step.

set -u
HERE="$(cd "$(dirname "$0")" && pwd)"

FILE="${1:-}"; MODE="${2:-}"; ARG="${3:-}"
usage() { echo "usage: task-step.sh <task-file> [--next|--continue] | <n> | --step <n> | --count | --paths <n>" >&2; exit 64; }
if [ "$FILE" = "--continue" ] || [ "$FILE" = "--next" ] || [ -z "$FILE" ]; then
  latest="$(ls -t .tasks/*.md 2>/dev/null | head -1)"
  if [ -n "$latest" ] && [ -f "$latest" ]; then
    [ -n "$FILE" ] && MODE="$FILE"
    FILE="$latest"
  fi
fi

[ -n "$FILE" ] || usage
case "$MODE" in ''|--continue) MODE=--next ;; --step) MODE="$ARG" ;; esac
[ -f "$FILE" ] || { echo "no such file: $FILE" >&2; exit 66; }

ANY=0; grep -q '^## Steps' "$FILE" || ANY=1
steps() { awk -v mode="$1" -v n="${2:-}" -v kinds="${3:-}" -v anywhere="$ANY" -f "$HERE/steps.awk" "$FILE"; }

LIST="$(steps list)"
total="$(printf '%s\n' "$LIST" | grep -c '^[0-9]')"
done_="$(printf '%s\n' "$LIST" | grep -c '^[0-9]*|x|')"
[ "$total" -gt 0 ] || { echo "NO STEPS in $FILE — steps are numbered lines under ## Steps: N. [ ] title" >&2; exit 3; }
has_step() { printf '%s\n' "$LIST" | grep -q "^$1|"; }

section() { # section <heading text> — the lines under "## <heading>" up to the next "## "
  awk -v h="## $1" '$0 == h { on = 1; print; next } /^## / { on = 0 } on { print }' "$FILE"
}

case "$MODE" in
  --count)
    echo "$done_ of $total done"; exit 0 ;;
  --paths)
    case "$ARG" in ''|*[!0-9]*) usage ;; esac
    has_step "$ARG" || { echo "no step $ARG in $FILE" >&2; exit 66; }
    steps paths "$ARG" | cut -d'|' -f2 | sort -u; exit 0 ;;
  --next)
    N="$(printf '%s\n' "$LIST" | grep '^[0-9]*| |' | head -1 | cut -d'|' -f1)"
    [ -n "$N" ] || { echo "PLAN DONE — $total of $total steps ticked"; exit 4; } ;;
  *[!0-9]*|'')
    usage ;;
  *)
    N="$MODE"
    has_step "$N" || { echo "no step $N in $FILE" >&2; exit 66; } ;;
esac

grep -m1 '^# ' "$FILE"
grep -m1 '^\*\*Type:\*\*' "$FILE"
# "**Mode:** manual" marks a plan the developer implements by hand, and it has
# to reach whoever is handed the step: /dev-implement refuses such a plan rather
# than building it for them. Printed only when the file has one, so an ordinary
# plan's output is unchanged.
grep -m1 '^\*\*Mode:\*\*' "$FILE" || :
echo
# The path, resolved here (--continue with no file picks the newest) and made
# absolute, because nothing else in the prompt carries it and .tasks/ is hidden
# from a glob: a fresh session was seen running branch.sh on an invented path
# and then building with no branch at all. Absolute, so the builder's later
# script calls work from whatever directory it has cd'd into.
ABS="$(cd "$(dirname "$FILE")" && pwd)/$(basename "$FILE")"
echo "**Task file:** $ABS"
echo
echo
section 'Acceptance criteria'
echo
section 'Do not touch'
echo
echo "## Step $N of $total ($done_ done)"
steps block "$N"

# The criteria above are the whole plan's. Without a word on which are for later, the
# bench's model built step 3's in step 2 in 3 of 6 runs, and broke the file doing it.
later="$(printf '%s\n' "$LIST" | awk -F'|' -v n="$N" '$1 + 0 > n + 0 && $2 != "x" { t = $0; sub(/^[^|]*\|[^|]*\|/, "", t); print "  - step " $1 ": " t }')"
if [ -n "$later" ]; then
  echo
  echo "### Not now"
  echo "Later steps, each built in a run of its own. Leave a criterion that only they meet unmet, and write no code for it:"
  printf '%s\n' "$later"
fi

# A profile command, unescaped. Read as text: the file is profile.sh's own, one key a line.
from_profile() { # from_profile <key>
  sed -n "s/^ *\"$1\": \"\(.*\)\",\{0,1\}\$/\1/p" .devskills/profile.json 2>/dev/null | head -1 | sed 's/\\"/"/g; s/\\\\/\\/g'
}
# The Check: as it runs here. Only one plain command of the project's own tooling: a
# prefix reaches the first command of a chain, and curl or docker belong on the host.
prefix="$(from_profile prefix)"
check="$(steps block "$N" | sed -n 's/^[[:space:]]*[-*]*[[:space:]]*\**Check:\**[[:space:]]*`\([^`]*\)`.*/\1/p' | head -1)"
case "$check" in *[\;\&\|\<\>\$]*) check="" ;; esac
case "$check" in
  npx\ *|npm\ *|pnpm\ *|yarn\ *|node\ *|vitest\ *|jest\ *|tsc\ *) ;;
  vendor/bin/*|./vendor/bin/*|phpunit*|composer\ *|php\ *) ;;
  pytest*|python\ *|python3\ *|tox*|poetry\ *|go\ *|cargo\ *|mvn\ *|bundle\ *|mix\ *|dotnet\ *) ;;
  *) check="" ;;
esac
# A scoped test goes through test.sh. Handed the raw command, the bench's model ran that
# instead and never called test.sh, so no run had a verdict to quote. The name is the
# Check:'s own filter, or the step's Red: when the Check: names the same test.
name=""
case "$(from_profile testScoped)" in *'{name}'*)
  name="$(printf '%s\n' "$check" | sed -nE 's/.* (--filter|-k|-t)[ =]([^ ]*).*/\2/p')"
  if [ -z "$name" ]; then
    red="$(steps block "$N" | sed -n 's/^[[:space:]]*[-*]*[[:space:]]*\**Red:\**[[:space:]]*`\{0,1\}\([^` ]*\).*/\1/p' | head -1)"
    [ -n "$red" ] && case "$check" in *"$red"*) name="$red" ;; esac
  fi
  case "$name" in *[!A-Za-z0-9_.:/-]*) name="" ;; esac ;;  # what test.sh takes
esac
if [ -n "$name" ]; then
  check="bash $(printf '%q' "$HERE")/test.sh --scoped $name"
elif [ -n "$prefix" ] && [ -n "$check" ]; then
  check="$prefix $check"
else
  check=""  # on the host it runs as written
fi
types="$(from_profile typecheck)"
if [ -n "$check" ] || [ -n "$types" ]; then
  echo
  echo "### Commands, as they run here"
  [ -n "$check" ] && printf -- '- Check: `%s`\n' "$check"
  [ -n "$types" ] && printf -- '- Types: `%s`\n' "$types"
fi

paths="$(steps paths "$N" | cut -d'|' -f2 | sort -u)"
if [ -n "$paths" ]; then
  echo
  echo "### Step paths status (disk / git):"
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    status="untouched"
    if [ -f "$p" ]; then
      if git status --porcelain "$p" 2>/dev/null | grep -q '^[ MADRCU?!]'; then
        status="modified in working tree"
      elif git log -1 --name-only 2>/dev/null | grep -q "^$p$"; then
        status="committed on current branch"
      else
        status="exists on disk"
      fi
    elif [ ! -e "$p" ]; then
      status="does not exist yet"
    fi
    printf '  - %s: %s\n' "$p" "$status"
  done <<EOF
$paths
EOF
fi
