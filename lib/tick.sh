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
# Exit 0 ticked, 3 already ticked (not an error — say so and move on),
# 4 refused (uncommitted work), 64 usage, 66 no such file or step.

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
     mv "$TMP" "$FILE" || { rm -f "$TMP"; echo "could not write $FILE" >&2; exit 66; } ;;
  3) rm -f "$TMP"; echo "step $N was already ticked — nothing to do"; exit 3 ;;
  *) rm -f "$TMP"; echo "no step $N in $FILE" >&2; exit 66 ;;
esac

sed -n "${LNO}p" "$FILE"
# A tracked task file is now a change itself, and the next step is refused for it.
if [ -n "$(uncommitted ":(literal)$NAME")" ]; then
  echo "Commit the tick too: git add '$FILE' && git commit -m 'Tick step $N'"
fi
exit 0
