# pi-dev-skills

<p>
  <a href="https://pi.dev"><img src="https://img.shields.io/badge/Pi_Coding_Agent-1B1B1B?style=for-the-badge" alt="Pi Coding Agent" /></a>
  <img src="https://img.shields.io/badge/Local_models-6E56CF?style=for-the-badge&logo=ollama&logoColor=white" alt="Local models" />
  <img src="https://img.shields.io/badge/Docker-2496ED?style=for-the-badge&logo=docker&logoColor=white" alt="Docker" />
  <a href="https://github.com/matasarei/pi-dev-skills/actions/workflows/checks.yml"><img src="https://img.shields.io/github/actions/workflow/status/matasarei/pi-dev-skills/checks.yml?style=for-the-badge&label=Checks" alt="Checks" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-3DA639?style=for-the-badge" alt="License: MIT" /></a>
</p>

Development skills for [Pi Coding Agent](https://pi.dev) engineered specifically for **local ~30B models** (such as **Inkling 2 Mini**, **Prism Bonsai 27B**, and **Qwen3 Coder 30B**).

Instead of relying on fragile multi-variable reasoning and prompt guesswork, these skills compute facts before prompts run, replace subjective scoring with binary yes/no checks, verify code quotes mechanically, and advance work one discrete step at a time.

---

## Why a Harness

A small local model can write the code. What it's bad at is finishing: it repeats a failing command, writes until the output limit, or stops with the work uncommitted. So we ran the same three-step task on Bonsai 27B with these skills and with plain Pi, three times each, with the same plan, settings and time limits. Plain Pi also had an `AGENTS.md` with the project's commands and the same working rules.

| Bonsai 27B, 3 runs each | Plain Pi | With these skills |
|---|---|---|
| **Runs fully finished**: every step ticked, all tests passing, types clean | 1 of 3 | **3 of 3** |
| **Steps ticked off** | 7 of 9 | **9 of 9** |
| **Average time** for the whole task | 63 min | **36 min** |
| Slowest run | 75 min | **47 min** |
| **Tool calls lost to the output limit** | 6 | **0** |
| **Commits made**, one asked for per step | 1 | **9** |
| Tokens read, average per run | 10.0M | **2.5M** |
| Tokens written, average per run | 77k | **39k** |

**Where the difference comes from.** Mostly the last step: plain Pi averaged 51 minutes on it, against 8 with the skills. Each time it began with two long edits that ran to the output limit and wrote nothing. In two of the three runs it then repeated one failing `sed -i` more than 300 times, until the time limit. The guard refuses that command, and stops a loop after a few calls. See [how the guard works](docs/mechanics.md#the-guard).

**What the skills don't improve:**
* **The code itself.** Both sides passed all 26 hidden tests in every run. The difference is in finishing, not in how well the model codes.
* **Every step.** The middle step was about three times slower with the skills, 26 minutes against 9.

This is one task and one model, so take it as a clear direction, not an exact speed-up. Inkling 2 Mini finished the same task with the skills in 16 minutes, but hasn't been run without them. Every run is in the [results](bench/space-city/results.md) (note 18), and [`bench/space-city`](bench/space-city/README.md) says how to repeat them.

---

## Recommended Models

These skills are optimized for ~30B parameter local coding models:

1. **[Inkling 2 Mini](https://lmstudio.ai/models/thinkingmachines/inkling-2-mini)** (`thinkingmachines/inkling-2-mini`) — Primary recommendation (32–48 GB+ RAM/VRAM, Apple Silicon MLX or GGUF on any hardware). Multimodal looped-layer MoE (26.4B total, 3.4B active; ~16.8–18.7 GB in native mixed NVFP4/MXFP8 or MLX mixed 8-bit; avoid uniform 4-bit/8-bit). Requires `inkling2_loop` support (LM Studio, Ollama, `llama.cpp`, or `mlx-lm#2086`/`mlx-serve`/`MTPLX`).
2. **[Prism Bonsai 27B](https://lmstudio.ai/models/prism-ml/bonsai-27b)** (`prism-ml/bonsai-27b`) — Compact fallback for lower-RAM Apple Silicon (16–24 GB+ RAM; 32–48 GB for 128k context). The LM Studio build is 2-bit ternary, and it is the one most of the [benchmark](bench/space-city/results.md) runs on. It finishes the benchmark task with these skills, in 3 of 3 runs at these settings, but more slowly: 36 minutes on average, against 16 in Inkling 2 Mini's one run.
3. **[Qwen3 Coder 30B](https://lmstudio.ai/models/qwen/qwen3-coder-30b)** (`qwen/qwen3-coder-30b`) — Tuned specifically for code generation, diff analysis, and fast tool calling. Text only, and not benchmarked here.
4. **[Qwen3.5 9B](https://lmstudio.ai/models/qwen/qwen3.5-9b)** (`qwen/qwen3.5-9b`) — The exception to the size: for lower-end hardware (8–12 GB VRAM) at 32k. One skill per session, not the whole cycle — see [What each window buys](docs/step-cycle.md#what-each-window-buys).

> **Crucial Server Requirement**: Set your model server's context window (LM Studio, Ollama, or llama.cpp) to **64k or 128k** (32k for the 9B). Local tool calling degrades or loops if it is left at the default 4k/8k. What each of those windows actually buys you — and what 32k does not — is measured in [What each window buys](docs/step-cycle.md#what-each-window-buys).

---

## Installation & Setup

```bash
# Pi 1.5.0, the version this package is tested with
npm install -g --ignore-scripts @earendil-works/pi-coding-agent@1.5.0

git clone https://github.com/matasarei/pi-dev-skills.git
pi install ./pi-dev-skills        # loaded from the checkout, not copied
```

To install it for one project only, or to see what applies after an edit, see [Installing for one project](docs/configuration.md#installing-for-one-project).

### Requirements
* **Pi 1.5.0** (Node.js 22.19 or newer).
* **Git** and **Bash** (macOS, Linux, or WSL on Windows. Native Windows Git Bash is unsupported).
* **GitHub CLI (`gh`)** for pull request skills (`gh auth login`).
* **Docker** (recommended — skills run tests inside project containers by default).

> **Invoking skills**: every skill is a Pi command. Type `/dev-plan add a CSV export` or `/dev-implement .tasks/csv-export.md`. [How a command runs](docs/step-cycle.md#how-a-command-runs)

---

## Configuration

**1. The model.** A complete provider for LM Studio is in [**`models.example.json`**](models.example.json). Copy it to `~/.pi/agent/models.json` (or merge its `lmstudio` provider into yours), then start Pi on one of its models:

```bash
pi --model lmstudio/thinkingmachines/inkling-2-mini
```

Each model has an entry like this one. For another model, start Pi with its `id` instead, e.g. `lmstudio/prism-ml/bonsai-27b`:

```json
{
  "id": "thinkingmachines/inkling-2-mini",
  "name": "Inkling 2 Mini",
  "input": ["text", "image"],
  "contextWindow": 131072,
  "maxTokens": 16384,
  "samplingParams": { "temperature": 0, "reasoning_effort": "none" }
}
```

Set `contextWindow` to the context length your server is actually configured with: every step is sized against it.

**2. The idle timeout**, so Pi doesn't drop a long tool call. In `~/.pi/agent/settings.json`:

```json
{ "httpIdleTimeoutMs": 1200000 }
```

That's all. [Configuration](docs/configuration.md) explains each value: the output limits, why reasoning is off, temperature 0 and the 20 minutes.

---

## The Skills & The Step Cycle

| Command | Purpose | Code Modified? |
|---|---|---|
| `/dev-init` | Detects project stack and writes repo conventions to `AGENTS.md` | Yes (`AGENTS.md`) |
| `/dev-plan <request>` | Investigates code, sizes steps against budget, writes `.tasks/*.md` | No |
| `/dev-plan-manual <request>` | Plans work **you** write by hand, one walkthrough at a time as you reach it | No |
| `/dev-implement <task>` | Builds one discrete step from the task file, commits it, ticks it off, and stops | Yes |
| `/dev-review` | Runs 12 yes/no checks on changed files with mechanical quote verification | No |
| `/dev-fix [<issue>\|<file>]` | Plans verified bug fixes into `.tasks/`, or applies post-review findings | Yes |
| `/dev-pr` | Pushes the step branch, opens stacked PR with `Depends on #` | No |
| `/dev-verify` | Runs test suites and exercises runtime behaviour inside Docker containers | No |
| `/dev-pr-review <pr>` | Reviews an external PR against a structured checklist | No |

### The Step Cycle

```
   /dev-init ──▶ /dev-plan ──▶ /dev-implement ──▶ /dev-review ──────────────▶ /dev-pr
(once per repo)                       ▲                 │                         │
                                      │        (unfixed findings)                 │
     /dev-fix ────────────────────────┤                 ▼                         │
(bug/issue plan)                      │             /dev-fix                      │
                                      │             (apply)                       │
                                      │                 │                         │
                                      └─────────────────┴── (next: --continue) ───┘
                                                            (pre-step: /compact or /new)

   /dev-plan-manual ──▶ you write the code ──▶ /dev-review ──▶ you fix it by hand
        ▲                 (you commit it)                          │
        └──────────────── (next: --continue) ──────────────────────┘
```

1. **Initialize** once per repository: `/dev-init` writes the project's commands and conventions to `AGENTS.md`.
2. **Plan**: `/dev-plan` checks the request against the code and splits it into steps that fit the model's window.
3. **Build**: `/dev-implement` does exactly one step on its own branch, commits it, ticks it and stops.
4. **Review**: `/dev-review` runs its checks. If something is left to fix, `/dev-fix` applies it.
5. **Open the PR**: `/dev-pr` pushes the branch and stacks the PR on the previous step's.
6. **Next step**: `/dev-implement <task-file> --continue`, after `/compact` or in a fresh session with `/new`.

To write the code yourself, use `/dev-plan-manual`: it plans the same way and walks you through one step at a time. [The Step Cycle](docs/step-cycle.md) has the details.

---

## What Keeps the Model on Track

* **The guard** blocks risky git commands and anything that would throw away uncommitted work, repairs common argument mistakes, and stops loops.
* **Runaway checks** stop a reply that repeats itself, and ask for a smaller change after a tool call is cut off.
* **Tests give one verdict line**, a failure shows what broke, and a new test has to fail before the code is written.
* **A step is ticked only when it's committed**, and each step gets its own stacked branch.
* **Review findings are checked against the files**, and dropped when the quoted code isn't there.

[Mechanics & Guardrails](docs/mechanics.md) says how each one works and what it's based on.

---

## Documentation

| Page | What's in it |
|---|---|
| [Configuration](docs/configuration.md) | every model setting and why it has that value, the idle timeout, installing for one project |
| [The Step Cycle](docs/step-cycle.md) | each stage in detail, how a command runs, what a 128k, 64k or 32k window buys |
| [Stacks, CI and Forges](docs/stacks.md) | supported languages, adding one, working without CI or without GitHub |
| [Mechanics & Guardrails](docs/mechanics.md) | the guard, loops, runaway replies, test verdicts, branches |
| [Troubleshooting](docs/troubleshooting.md) | missing commands, `terminated` replies, loops, blocked commands |
| [Benchmark](bench/space-city/README.md) | how the runs are measured, and [every result](bench/space-city/results.md) |
| [Contributing](CONTRIBUTING.md) | how to test and submit a change |

---

## License

[MIT](LICENSE)
