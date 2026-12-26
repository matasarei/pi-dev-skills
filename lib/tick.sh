#!/usr/bin/env bash
# Tick one step of a task file, and say what landed.
#
# /dev-implement used to do this by hand: find "N. [ ] title", rewrite it as
# "N. [x] title — what landed". It is the smallest edit in the cycle and the
# easiest to get subtly wrong, and when it goes wrong nothing complains — the
# step simply stays unticked, and the next run rebuilds what was just built.
#
#   tick.sh <task-file> <n> [<what landed>]
#
# steps.awk does the ticking (mode=tick), so whatever shape the parser accepts
# is ticked the way the parser reads it: the box right after the number becomes
# "[x]", a header with no box there ("**3.** title", "### Step 3 — title",
# "1. Add [ ] rendering") gets " [x]" put after its number, and a box later in
# the title is left alone.
#
# Refused while anything but the task file is uncommitted: a bench run ticked a step
# whose test file it had left out of the commit, and branch.sh then refused the next
# step for it. The same test as branch.sh, so a ticked step is one the next can follow.
#
# Refused too while the profile's `typecheck` reports errors in files this step changed: a
# bench run added 11, called them pre-existing and ticked. Errors elsewhere refuse only
# when the types were clean where the step began, which the tick before it recorded in
# .devskills/types-clean; otherwise they are listed and the step is ticked.
#
# Exit 0 ticked, 3 already ticked (not an error — say so and move on),
# 4 refused (uncommitted work or type errors), 64 usage, 66 no such file or step.

set -u
HERE="$(cd "$(dirname "$0")" && pwd)"

FILE="${1:-}"; N="${2:-}"; NOTE="${3:-}"
usage() { echo "usage: tick.sh <task-file> <n> [<what landed>]" >&2; exit 64; }
[ -n "$FILE" ] || usage
case "$N" in ''|*[!0-9]*) usage ;; esac
[ -f "$FILE" ] || { echo "no such file: $FILE" >&2; exit 66; }

# The step header, by line number, so the note is appended to the right line even
# when a later step's title repeats the words.
ANY=0; grep -q '^## Steps' "$FILE" || ANY=1
LNO="$(awk -v mode=lineno -v n="$N" -v anywhere="$ANY" -f "$HERE/steps.awk" "$FILE")"
[ -n "$LNO" ] || { echo "no step $N in $FILE" >&2; exit 66; }

# Uncommitted paths in the task file's repository; none when it is in no repository.
DIR="$(dirname "$FILE")"; NAME="$(basename "$FILE")"
uncommitted() { git -C "$DIR" status --porcelain -- "$@" 2>/dev/null; }
# Asked before the temp file is written, which would be one of them.
LEFT="$(uncommitted ':(top)' ":(exclude,literal)$NAME")"

# The project the task file belongs to: the nearest folder above it with a profile.
PROJ="$(cd "$DIR" && pwd -P)"
while [ ! -f "$PROJ/.devskills/profile.json" ] && [ "$PROJ" != / ]; do PROJ="$(dirname "$PROJ")"; done

# Where this step began: the previous step's branch or the base branch, whichever is
# nearer. On neither, the last commit is taken as the step.
step_base() {
  slug="$(basename "$FILE" .md)"
  main="$(sed -n 's/.*"baseBranch"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' .devskills/profile.json | head -1)"
  head="$(git rev-parse HEAD)"; best=""
  for ref in "step/$slug-$((N - 1))" "${main:-main}" "origin/${main:-main}"; do
    at="$(git merge-base "$ref" HEAD 2>/dev/null)" || continue
    [ "$at" = "$head" ] && continue
    if [ -z "$best" ] || git merge-base --is-ancestor "$best" "$at"; then best="$at"; fi
  done
  [ -n "$best" ] || best="$(git rev-parse --verify --quiet HEAD~1)"
  printf '%s\n' "$best"
}

# Prints what to say about the types. Returns 1 when the step must not be ticked.
types_ok() {
  cd "$PROJ" 2>/dev/null || return 0
  cmd="$(sed -n 's/^ *"typecheck": "\(.*\)",\{0,1\}$/\1/p' .devskills/profile.json 2>/dev/null | head -1 | sed 's/\\"/"/g; s/\\\\/\\/g')"
  [ -n "$cmd" ] && git rev-parse --verify --quiet HEAD >/dev/null 2>&1 || return 0
  limit="$(sed -n 's/^ *"timeoutTool": "\(.*\)",\{0,1\}$/\1/p' .devskills/profile.json | head -1)"
  if out="$(${limit:+"$limit" 300} bash -c "$cmd" 2>&1)"; then
    git rev-parse HEAD > .devskills/types-clean
    return 0
  fi
  # "path(3,7): error TS…", or "path:3:7 - error TS…" in colour.
  esc="$(printf '\033')"
  errors="$(printf '%s\n' "$out" | sed "s/$esc\[[0-9;]*m//g" | grep -E '^[^ ].*(\([0-9]+,[0-9]+\):|:[0-9]+:[0-9]+ -) error ')"
  if [ -z "$errors" ]; then
    echo "Types: not checked — the type check named no file: $(printf '%s\n' "$out" | grep -v '^npm notice' | grep -m1 .)"
    return 0
  fi
  base="$(step_base)"
  mine="$(printf '%s\n' "$errors" | while IFS= read -r e; do
    f="$(printf '%s\n' "$e" | sed -E 's/(\([0-9]+,[0-9]+\):|:[0-9]+:[0-9]+ -) error .*//')"
    [ -n "$base" ] && ! git diff --quiet "$base" HEAD -- "./${f#./}" 2>/dev/null && printf '%s\n' "$e"
  done)"
  if [ -n "$mine" ]; then
    echo "TICK refused — type errors in files step $N changed, so they are this step's to fix, not pre-existing:"
  elif [ -n "$base" ] && [ "$(cat .devskills/types-clean 2>/dev/null)" = "$base" ]; then
    mine="$errors"
    echo "TICK refused — the types were clean before step $N, so these errors come from it:"
  else
    echo "Types: errors in files step $N did not change. Name them in the report:"
    printf '%s\n' "$errors" | head -5
    return 0
  fi
  printf '%s\n' "$mine" | head -10
  more=$(( $(printf '%s\n' "$mine" | wc -l) - 10 ))
  [ "$more" -gt 0 ] && echo "(and $more more)"
  echo "Fix them, git add, git commit, then tick again."
  return 1
}

TMP="$FILE.tick.$$"
awk -v mode=tick -v n="$N" -v note="$NOTE" -v anywhere="$ANY" -f "$HERE/steps.awk" "$FILE" > "$TMP"
case $? in
  0) if [ -n "$LEFT" ]; then
       rm -f "$TMP"
       echo "TICK refused — step $N has uncommitted work:" >&2
       printf '%s\n' "$LEFT" | head -10 >&2
       echo "git add this step's files, git commit, then tick again. A file that is not this step's: leave it, and say so in the report." >&2
       exit 4
     fi
     SAID="$(types_ok)" || { rm -f "$TMP"; printf '%s\n' "$SAID" >&2; exit 4; }
     mv "$TMP" "$FILE" || { rm -f "$TMP"; echo "could not write $FILE" >&2; exit 66; } ;;
  3) rm -f "$TMP"; echo "step $N was already ticked — nothing to do"; exit 3 ;;
  *) rm -f "$TMP"; echo "no step $N in $FILE" >&2; exit 66 ;;
esac

sed -n "${LNO}p" "$FILE"
[ -n "$SAID" ] && printf '%s\n' "$SAID"
# A tracked task file is now a change itself, and the next step is refused for it.
if [ -n "$(uncommitted ":(literal)$NAME")" ]; then
  echo "Commit the tick too: git add '$FILE' && git commit -m 'Tick step $N'"
fi
exit 0
