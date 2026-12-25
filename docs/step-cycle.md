# The Step Cycle

How the commands hand work to each other, one step at a time, and how big a step can be.

The [README](../README.md#the-step-cycle) has the diagram.

## The stages

### Initialize

`/dev-init`, once per repository, inspects the project and writes its build, test and lint commands and its conventions to `AGENTS.md`.

### Plan

`/dev-plan` writes a task file in `.tasks/`. Scripts do the parts code can decide:

- `plan-input.sh` works out what you passed: a sentence, a file or an issue
- `plan-check.sh` checks that the paths the plan names are real
- `step-budget.sh` sizes each step against `contextTokens`, the active model's `contextWindow`
- `steps.awk` is the one parser all of them share

For a bug, `/dev-fix <issue>` finds the root cause and writes the plan to `.tasks/fix-<slug>.md`.

### Or plan it for yourself

`/dev-plan-manual` is for a repository that doesn't accept generated code, and for learning a codebase by changing it. It writes the same task file, marked `**Mode:** manual`, then one step's walkthrough at a time as you reach it: where to work, which pattern in the repository to follow, and why, but never code you could paste.

- `/dev-implement` refuses a plan with that marker.
- `/dev-review` reads your code as usual, and hands its findings to you, not to `/dev-fix`.
- `branch.sh` refuses the next step until you have committed the last one yourself.

### Build

`/dev-implement` gives the model exactly one step, through `task-step.sh`, on a stacked branch named `step/<slug>-<n>`. One step per run is enforced, not asked for:

- **Before the model reads anything,** `step-start.sh` cuts the branch and checks the budget. When the branch is refused it prints a `STOP` line, which `pi/commands.js` shows to you instead of starting the model.
- **Once the step is committed and ticked** on a clean tree, `pi/commands.js` refuses every further tool call except the report's `learned.md` line. The third refusal ends the run.
- **A step script named for another step** is refused throughout.

### Review

`/dev-review` runs 12 checks against the changed files. If it's clean, go on to `/dev-pr`. If blockers or warnings are left, `/dev-fix` applies the verified findings, one commit per finding.

### Open the pull request

`/dev-pr` pushes the branch and opens the PR, with `Depends on #` when it is stacked on another.

### Next step

`/dev-implement <task-file> --continue`. Before it, choose what happens to the context:

- **`/compact`**, or just stay in the session, to keep the conversation while pruning raw tool output.
- **`/new`** for a fresh session, when the context has grown past about 60k–80k tokens.

What a step learned about the repository is kept between sessions in `.devskills/learned.md`.

## How a command runs

Every skill is a Pi command, and deliberately not a Pi skill: Pi would list each one in the system prompt and leave its `!` lines unrun.

`pi/commands.js` registers one command per `skills/*/SKILL.md`. `pi/expand.js` runs the `!` lines in your project, with `$ARGUMENTS` replaced by what you typed, quoted so none of it runs. The result is sent as your message, so the model starts from facts already computed.

## What each window buys

One step's whole cycle — `/dev-implement` → `/dev-review` → `/dev-fix` → `/dev-pr` in a single
context — measured on this repository at ~9 tokens per line of source, with the four skills'
prompts and their injected facts summing to ~21k:

| Server window | Step cap | One cycle | Verdict |
|---|---|---|---|
| **128k** | 1,572 lines | ~35k tokens (26%) | Comfortable. The whole cycle, with room for retries. |
| **64k** | 786 lines | ~28k tokens (42%) | Fits, with about half the window free. |
| **32k** | 393 lines | ~24.5k tokens (74%) | **Not the full cycle.** Run one skill per session, clearing between them. |

`pi/commands.js` passes the selected model's `contextWindow` from `models.json` to `profile.sh`
as `DEV_SKILLS_CONTEXT`, and `step-budget.sh` sizes every step against it, so a plan written on a
128k machine is sized for 128k. A cached profile reports the window of the model you run now, so
switching models needs no `--reprofile`. Outside Pi, set `DEV_SKILLS_CONTEXT` yourself. Inside
Pi, a value you export applies only to a model whose entry has no `contextWindow`. With nothing set
the default is 100,000. **A step sized for a window you do not have still runs — it
just degrades**, which is why the number comes from the model rather than being assumed.

The 9B option under [Recommended Models](../README.md#recommended-models) is 8–12 GB VRAM at 32k: good for
`/dev-plan`, `/dev-review` and `/dev-pr` one at a time, not for the cycle in one context.
