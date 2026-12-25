# Configuration

The [README](../README.md#configuration) has the two files to set up. This page says what each setting does and why it has that value.

## Model settings

These are the values in [`models.example.json`](../models.example.json):

| Model | Window (`contextWindow`) | Output limit (`maxTokens`) |
|---|---|---|
| Inkling 2 Mini | 128k | 16k |
| Prism Bonsai 27B | 128k | 12k |
| Qwen3 Coder 30B | 128k | 16k |
| Qwen3.5 9B | 32k | 8k |

### Window

Set `contextWindow` to the context length your server is actually configured with. Every step is sized against it: see [What each window buys](step-cycle.md#what-each-window-buys).

### Output limit

**Why a limit at all?** A model sometimes starts repeating itself inside a tool call's arguments. LM Studio holds those back until they're complete, so nothing can see it until the limit ends it.

**Why 12k for Bonsai?** Its largest clean reply on the bench is 8,689 tokens, a `write` of about 36,000 characters, so 12k leaves headroom. A 10,901-token `edit` also finished, but it was a runaway that closed itself. Coming down from 16k shows no clear saving so far: logged cut-offs took 439–497 s at 12k and 421–539 s at 16k. The other two 128k models keep 16k, since a lower limit hasn't been tried on them.

**When to raise it:** at 12k, a `write` past about 50,000 characters is cut off and refused (`finish_reason: length`).

### Reasoning off

In agent loops local models spend 30–90 seconds on `<think>` tokens before every single tool call, often simulating tool output instead of calling the tool. Those tokens also share the output limit. Without them, latency drops to 1–3 seconds and real tool output grounds the model.

`samplingParams` sends `"reasoning_effort": "none"` with every request, and the entries leave Pi's own `reasoning` flag off, so no thinking level switches it back on unseen. For Inkling 2 Mini this doesn't disable its 3× internal layer loop.

### Temperature 0

It's what the skills are built and tested with. On the bench, Bonsai's model-card sampling (0.7) did no better: 2 full passes of 3, against 3 of 3 at 0, too close to tell apart. The one exception is a retry after a [cut-off tool call](mechanics.md#inside-a-tool-call), which runs at 0.3.

## Idle timeout

LM Studio sends nothing while a model writes a tool call's arguments, so a long `edit` or `write` is minutes of silence. Pi's 5-minute default drops it as `terminated`, and a retry at temperature 0 can write the same long call again.

**Why 20 minutes?** A full 16k reply takes about 15 minutes at the slowest speed seen on Bonsai, so 20 minutes clears it and still ends a real hang. `/dev-*` commands warn once a session when a local model runs below it, and the bench refuses to start.

## Installing for one project

`pi install` with a local directory records its path in `~/.pi/agent/settings.json` and loads the package from there. Add `-l` to install it for one project only: that is written to `.pi/settings.json` and loaded once the project is trusted.

There is nothing to sync after an edit. A changed `SKILL.md` or `lib/` script applies on the next command, and a changed `pi/*.js` after `/reload`.

## Permissions

Pi has no plan mode and no per-tool permission prompts, so there is nothing else to configure. Tools run with your own OS permissions, `/dev-plan` writes `.tasks/` like any other file, and `/tmp` needs no allow-list. [The guard](mechanics.md#the-guard) is what stands between a model and a destructive git command.
