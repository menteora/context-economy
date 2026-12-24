# Creating a tool

## Scripts

Store them in `scripts/agent-tools/`. A script must:

- take explicit arguments and have `--help`;
- print compact output by default, with an option to save the full output to a file;
- preserve the exit code, failures and the error text needed to diagnose them;
- redact secrets;
- have a focused test or a reproducible dry run, and be executable (run it as `./script`, not `bash script`).

Then make it discoverable:

1. Add one row to `scripts/agent-tools/README.md` (create it from [AGENT_TOOLS_README.md](AGENT_TOOLS_README.md)). Every session loads this table, so keep it short, and always under 10,000 characters: beyond that Claude Code injects only a preview.
2. Check that `.claude/settings.json` has a `SessionStart` hook running `cat "$CLAUDE_PROJECT_DIR"/scripts/agent-tools/README.md 2>/dev/null || true`. If not, merge it into the existing hooks without a `matcher`, so that it also fires after `/clear` and compaction.
3. Add its registry row in the same commit.

## Subagents on a cheaper model

Consider `.claude/agents/<task-shape>.md` with a lower-tier `model` only when the task recurs across cycles, needs no judgment, and a wrong result is cheap to catch. Log the first occurrence as a candidate and create nothing.

Its prompt must tell it to do the work directly without further subagents, answer tersely, not re-read files, and hand back anything that needs a decision. Claude Code lists agents by itself, so only the registry row is needed.
