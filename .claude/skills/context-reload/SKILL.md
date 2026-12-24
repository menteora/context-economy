---
name: context-reload
description: Reload the scripts/agent-tools/README.md index of available agent tooling into context. Use after /clear, or whenever the agent-tools table dropped out of context.
---

# Context reload

Reload things future sessions already worked out, without re-running a full session start.

## Token efficiency

For the rest of the session: don't spawn Agent/fork subagents for work doable directly in a few tool calls — reserve delegation for genuinely large or independently-scoped work, and say so briefly before doing it. Verify with targeted tests/greps once confidence is already high, not a full-suite rerun by default. Keep replies short — no long restatements of work already done. Don't re-read files already read earlier in the session.

## Reload the agent-tools index

Normally `scripts/agent-tools/README.md` is injected automatically at session start (`SessionStart` hook, `.claude/settings.json`). A `/clear` or a long compacted conversation can drop it from context. Re-surface it on demand, without re-running a full session start.

1. Read `scripts/agent-tools/README.md`.
2. If the file doesn't exist yet, say so plainly — there are no agent tools registered yet — and stop.
3. Print the table's contents back to the user verbatim (don't summarize or reword it — the table is already short by convention).

Bootstrapping a feature cycle's delegation plan is not this skill's job — invoke `context-retrospective` and/or `context-plan` directly when that's what's needed.
