# Troubleshooting

* **`/dev-*` commands missing**: `pi list` should show this checkout among the packages. Run `/reload` after a change to `pi/*.js`, and start with `pi --verbose` to see extension errors at startup.
* **`A reply started repeating itself`**: The runaway check stopped a reply, and the run continues with a nudge. `This run stops here.` means it happened 3 times in one command: run `/new`, then `/dev-implement .tasks/<task>.md --continue`.
* **A reply ends with `terminated` after about 5 minutes**: Pi's idle timeout dropped a long tool call while the server was silent. Set `httpIdleTimeoutMs` as in [the model setup](configuration.md#idle-timeout) and restart Pi.
* **Tool calls truncate or loop**: Server context window is below 64k. Increase context length in LM Studio or set `OLLAMA_CONTEXT_LENGTH=65536`.
* **Model stuck in a retry loop or context bloated**: Repeated failed tool calls (e.g. failing edits or syntax errors) can fill the context with identical failure traces, trapping `temperature: 0` models in repetitive retry loops. The guard ends such a run with `This run stops here.`, in its last refusal or, for calls that fail validation, in a notification; the step is left unfinished, with its uncommitted work still in the tree, and a later step's `BRANCH refused` names it. Check the tree before you resume:
  * **Fresh Session (`--continue`)**: Run `/new` for a fresh session, then `/dev-implement .tasks/<task>.md --continue`. Progress is tracked on disk in `.tasks/` and git branch commits, instantly clearing out thousands of poisoned context tokens.
  * **`/compact`**: If staying in the active session, run `/compact` to prune verbose tool error outputs while retaining high-level instructions and decisions, then resume with `/dev-implement .tasks/<task>.md --continue`.
* **Guard blocked a command**: The guard refused a destructive git command (force-push, commit amend, base branch push, or one that throws uncommitted work away). Commit changes normally and use `/dev-pr`. To really discard work, run the git command yourself.
* **Findings dropped as unverifiable**: The model quoted code that did not exist in the file. Ensure `temperature: 0`.
