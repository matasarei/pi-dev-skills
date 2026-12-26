# Mechanics & Guardrails

What runs around the model while it works, and why each part exists. Most of these answer a failure seen in the [benchmark](../bench/space-city/results.md).

- [The guard](#the-guard): [refusals](#what-it-refuses), [repairs](#what-it-repairs), [loops](#loops), [hints](#hints-it-adds)
- [Replies that run away](#replies-that-run-away)
- [The edit tool](#the-edit-tool)
- [Tests](#tests): [verdict line](#one-verdict-line), [red first](#red-first), [open tests](#open-tests), [clean clone](#the-clean-clone-check)
- [Steps and branches](#steps-and-branches)
- [Checking the model's claims](#checking-the-models-claims)
- [Limits on what the model reads](#limits-on-what-the-model-reads)
- [How this toolkit is tested](#how-this-toolkit-is-tested)

## The guard

`pi/guard.js` is a Pi extension that sees every tool call before it runs.

### What it refuses

| Refused | Details |
|---|---|
| **Risky git** | force pushes, amended commits, skipped hooks, pushes to `main`/`master`, commits on the base branch, `gh pr merge` |
| **Losing uncommitted work** | `git checkout`, `restore`, `reset --hard`, `switch -f` or `clean`, but only when there is work to lose (`pi/discard.js` asks git first). `git clean -x` and `git stash drop` or `clear` are always refused |
| **Deleting dependencies** | `node_modules`, `vendor` or a lock file, in any project |
| **Running on the host what belongs in the container** | the project's test runner or installer, when the profile's `exec.kind` is `image` or `compose`. It names `test.sh`, the profile's `install` or its `exec.prefix` instead |
| **`sed -i`** | it points to `edit` instead |
| **A `write` that changes nothing** | Pi would answer `Successfully wrote`, and the model would take that for a fix it never made |

**Why `sed -i`?** In the bench every one was an edit-sized change written as a pattern over the whole file. On macOS all 14 failed, because BSD sed reads the word after `-i` as a backup suffix, and in two runs the repeats ended the session.

### What it repairs

The argument mistakes local models make most:

- an unescaped backslash in a grep pattern
- a file passed to `find` as its directory
- a bash timeout in milliseconds, where Pi wants seconds
- line endings that differ from the file

### Loops

The guard refuses a call that repeats, and tells the model to stop and say what blocks it. Two patterns count:

- the same call three times in a row
- the last 12 calls being 3 or fewer different calls, each made more than once

**The third such refusal within 40 calls ends the run.** Refusals of a repeated edit or a no-op write count too.

A call that fails validation never reaches the guard, because Pi rejects it first. The guard counts those afterwards, toward the same limit. Five identical ones in a row, or a short cycle of them with other calls, abort the run and notify you, without the model getting a turn to report.

### Hints it adds

Some results tell the model too little to act on, so the guard adds the missing part:

| After | It adds | Source |
|---|---|---|
| a syntax error in a JS/TS file | which block never closes, and the line its close belongs before | `pi/brackets.js` |
| `tsc` errors | each line `tsc` names, as the file holds it now | `pi/tsc-lines.js` |
| an `edit` whose text wasn't found | which of `oldText`'s lines matched where, and the first that didn't | `pi/edit-miss.js` |
| the same test failing twice | what each line of the test returned; see [Open tests](#open-tests) | `pi/test-trace.js` |

**Why?**

- **Syntax errors:** vitest reports `Unexpected end of file` at the file's last line, and the bench's model spent 30–40 calls looking for a missing `});`. Replayed with the hint, it went to the right place in both stalls where one block was left open. In a third, where a whole-file `sed` had removed 53 closes, it restored the file with `git checkout` instead.
- **Missed edits:** Pi says only that the text wasn't found. In run `20261109-175338-pi` the model spent about 630 s resending 40–76 lines from memory to fix two one-line errors.

## Replies that run away

At `temperature: 0` a model sometimes starts repeating itself and writes on to the output limit. Both checks below work only during a `/dev-*` command, so your own prompts are never touched. They share one count: **the third in a command ends its run.**

### In text

`pi/runaway.js` spots a reply whose last 200 characters have appeared 3 times. The reply is stopped, and the model is asked for one tool call. Pi leaves the stopped reply out of the next request, so the repetition can't feed the next one. Left alone, it would run for about 8 minutes and then end the session.

### Inside a tool call

The server holds a tool call's arguments back until they are complete, so nothing can see a runaway there, and the first one costs its full time. Pi would then tell the model to send the same call again. `pi/cut-off.js` changes what happens next:

- the model is asked for a smaller change
- each reply is limited to 4096 tokens, about 2 minutes against the 7–9 logged
- the temperature goes from 0 to 0.3

In replays of two logged cut-offs the model got out 4 of 4 times at 0.3 and 1 of 2 at 0, so that's a few samples, not a rate. A whole-file `write` over about 16,000 characters can't finish after that, so the model has to change less at a time. A session you reopen with `pi --continue` keeps these settings and starts its count again.

## The edit tool

`pi/edit.js` is Pi's own `edit` tool, registered again with a repair in front. Local models often send `edits` as a JSON string, and get the JSON wrong.

| What the model sent | What happens |
|---|---|
| raw newlines inside the values, which `JSON.parse` rejects | parsed |
| the wrong closers at the end, such as `}]}` | replaced with the right ones |
| a repeated key whose later value is empty, `null`, identical or inside the first, such as `"newText": "the fix", "newText": ""` | the first value is kept. `JSON.parse` would keep the last, delete the text and report success |
| a repeated key with different text, or anything else it can't read | refused, with the JSON error |

**A refusal asks for the same change in a simpler shape:** one edit with `path`, `oldText` and `newText` as plain arguments, in parts of about 40 lines if it's long. It doesn't suggest `write`: when it did, the bench's model spliced the file from the shell and broke it.

**The tool's schema shows that simpler shape too,** with only `path` required. The bench's model nested the JSON wrongly in half or more of its edits over about 2,500 characters. In replays of two such calls, the simpler schema got a valid edit in 2 of 4 runs, against 0 of 4 for Pi's; the other two were cut off at the output limit. That missed the rule set for it, 3 of 4, so it's on trial until a bench run shows more.

It only sees a string `edits`. A repeated key in real JSON arguments is lost before this runs.

## Tests

### One verdict line

`lib/test.sh` picks `test` or `testScoped` from the profile, wraps it in `timeoutTool`, runs it, and prints one line with the runner's own summary:

| Verdict | Means |
|---|---|
| `TEST PASS \| OK (43 tests, 118 assertions)` | everything passed |
| `TEST FAIL \| …` | something failed |
| `TEST OPEN \| … \| open: <name>` | only recorded [open tests](#open-tests) fail |
| `TEST MISSING — …` | the project has no test command |
| `TEST TIMEOUT — …` | no result in time, which is a failure |

Below a failure come the runner's last 20 lines and, when they leave it out, what broke: up to five different errors, each under the name of the first test it broke. A null `timeoutTool` is declared in the verdict, not dropped silently.

**Why?** These decisions used to be prose in three separate skills, and a model that dropped one of them reported "tests pass" with nothing behind it.

### Red first

A test written after the code can pass either way, so a green line alone never proves it means anything. `lib/test.sh --red <name>` runs a step's test before its code exists, and says whether it failed as a test:

| Verdict | Means |
|---|---|
| `RED PROVEN \| …` | at least one test ran and failed |
| `RED NOT PROVEN — …` | it passed |
| `RED UNCLEAR \| …` | a parse, collection or build error, or an unrecognised runner |
| `RED UNCLEAR — no testScoped …` | the profile has no `testScoped` carrying `{name}` |

- **In the plan:** every step has a `Red:` line, the test that must fail first or `none — <reason>`. `plan-check.sh` refuses a step without it.
- **In the build:** `/dev-implement` writes that test before any production line.
- **In the review:** the verdict is kept in `.devskills/red-result`, and `/dev-review` (C11) and `/dev-pr` read it there, not from the model.

A red record counts only on the branch it was recorded on, with its commit at or behind HEAD. So run red after the step branch is cut, and don't rename the branch afterwards.

### Open tests

A model can write a test that can never pass and not see it, and a step that won't tick blocks every step after it. There are two ways out:

1. **A trace.** On the 2nd failing run with the same result, for a vitest test the step added, the guard runs that test once more, traced. The model sees what each line returned and the values its expects check, e.g. `219| manager.placeZone(5, 5, ZoneType.Residential); // 100   returned false → manager.funds = 1000`. Shown only the test's code, the bench's model kept blaming its own code. Shown the trace, it fixed the test in 4 of 6 replays.
2. **An open test.** After 5 failing test runs in a `/dev-implement` session, `pi/commands.js` offers the model `lib/test-open.sh`, which records a failing test **as long as the step added it**. A test that was there before can't be opened.

An open test stays in and keeps failing. `test.sh` says `TEST OPEN`, the step can be committed and ticked, and `/dev-pr` still refuses until the test passes. Nothing can tell a wrong test from a real bug here, which is why it's flagged and not passed: a real bug can go on to the next step, named in its report.

### The clean-clone check

`lib/verify-clean.sh` clones HEAD somewhere empty and runs the profile's test command there. A suite then can't pass because of an uncommitted file, a stale install or a cached artefact. It needs no network, forge or remote.

It's slower than `test.sh` by a clone, so it never runs by itself. Run it before a pull request, or whenever the profile says `verification: local-only`.

## Steps and branches

**Ticking a step.** `lib/tick.sh <task-file> <n> "<what landed>"` rewrites `N. [ ] title` as `N. [x] title — what landed`. A step left unticked is a step the next run builds again, so it doesn't guess:

- a step written in any other shape is refused
- a second tick does nothing
- it answers `TICK refused` while anything but the task file is uncommitted, and names the files, so a ticked step is one the next step can start from
- it runs the type check, and answers `TICK refused` for errors in files the step changed. Errors in other files refuse it only when the step before ticked with clean types; otherwise they're listed, for the report. A check that can't run is said to be `not checked` and refuses nothing

**What a step is shown.** `lib/task-step.sh` prints the whole plan's criteria and one step, so it adds two things:

- **Not now:** the titles of the later steps. Without them the bench's model built step 3 during step 2 in 3 of 6 runs.
- **Commands:** the step's `Check:` and the type check (`typecheck` in the profile), as they run in the project's container. A `Check:` that is one scoped test is given as a `test.sh --scoped` call: handed the raw command, the bench's model never ran `test.sh`.

A profile written before this has no `typecheck`; `lib/profile.sh --reprofile` adds it.

**Stacked branches.** `lib/branch.sh <task-file> <n>` cuts `step/<slug>-<n>` from the previous step's branch when it exists, and from the base branch otherwise. That is what makes the pull requests stack: with the wrong base, a step's PR would show every earlier step's diff too. An existing branch is switched to, never cut again. A switch is refused while the tree is dirty, so half of one step can't follow into another step's PR.

## Checking the model's claims

- **Findings:** `lib/findings-check.sh` compares quoted code with the files on disk, and drops findings whose quote isn't there.
- **Routes:** `lib/http-check.sh` checks an HTTP response beyond its status code: connection failures, a redirect to a login page, empty pages, framework error screens (in English), missing expected content, and crash or traceback signatures for PHP, Python, Node, Java, Go, Ruby and SQL engines.

## Limits on what the model reads

- **The review queue:** `lib/changed.sh` collapses build and vendor output to a count and caps the queue at 200 entries (`DEV_SKILLS_QUEUE_CAP`), and says when it cut something. An un-ignored `build/` directory once took the queue from three lines to three hundred. It's ordered by risk, so what gets cut is the least risky.
- **The skills:** each `SKILL.md` is capped at 90 lines and `5,000 bytes`, enforced by `evals/skills/size.sh`.

## How this toolkit is tested

```bash
bash evals/run-all.sh             # every suite; exits non-zero if any failed
bash evals/lib/<script>.sh        # one suite
shellcheck --severity=warning lib/*.sh evals/*.sh evals/*/*.sh
```

| Part | Covered by |
|---|---|
| The guard's rules | `evals/guard/cases.sh`, `evals/guard/discard.sh` |
| The hints | `evals/pi/brackets.sh`, `evals/pi/tsc-lines.sh`, `evals/pi/edit-miss.sh`, `evals/pi/test-trace.sh` |
| The edit tool | `evals/pi/edit.sh` |
| All of it through real Pi | `evals/pi/live-loop.sh`, which skips when Pi isn't installed |

`pi install` loads the checkout in place, so there is nothing to sync. Run `/reload` after editing `pi/*.js`, and `pi --verbose` to see what loaded at startup.
