---
name: context-retrospective
description: Find what filled the context in past Claude Code sessions and fix the largest avoidable cost. Use when the user asks for a retrospective, or when a cycle cost far more context than expected or hit the same friction repeatedly.
---

# Context retrospective

Find the one or two largest avoidable costs of a cycle and remove them. Stop early when nothing stands out: a retrospective that costs more than it saves is waste.

Run it in a fresh session (after `/clear`, or as a [[context-plan]] item). At the end of a long session every step re-sends the whole conversation. If the current session is long, say so and suggest `/clear` first.

## 1. Measure

Run this skill's [scripts/context-report.py](scripts/context-report.py) from the project root. Do not read transcripts yourself.

- no arguments: the latest session other than this one; `--last N` for more;
- `--chain .scratch/context-plans/sessions.log`: every session of a plan chain;
- session ids or `.jsonl` paths: exactly those sessions.

It prints token totals by type and the commands ranked by characters re-sent, subagents included. Those are characters Claude received, already cut by Claude Code's own limits. Never estimate savings from raw output Claude did not receive.

## 2. Decide

Read `.scratch/context-retrospectives/automation-registry.md` if it exists. If a tool already covers a top command but was not used, that is a discoverability problem: raise its `Missed reuse`, do not build another. Do not rebuild a `retired` tool for the reason it was rejected.

For each command that dominates the ranking, take the first option that works:

1. a quieter flag or a narrower query;
2. a one-line instruction where it will be read, or removal of the one that caused the waste;
3. a hook that filters the output without Claude having to remember it;
4. a script, only for deterministic work, following [AUTOMATION.md](AUTOMATION.md).

If nothing dominates, or the fix is not clearly cheaper than the waste, record "no action" and go to step 4.

Audit `CLAUDE.md` and `AGENTS.md` with [AUDIT.md](AUDIT.md) only if they changed in the cycle or an instruction caused friction. Run the optional [codeburn](CODEBURN.md) scan only if the user asks.

## 3. Validate

Fewer characters are not a saving by themselves: a filter that hides a needed detail adds turns. Keep a change only if:

- exit codes and error details survive, shown on one passing and one failing run;
- in the next comparable cycle, total tokens per completed task fall with the same checks passing. Until then its status is `observe`, not `active`.

Compare token types separately: cache reads, cache writes, input and output have different prices.

## 4. Record

Write `.scratch/context-retrospectives/YYYY-MM-DD-<initiative or session>.md`, at most 300 words: sessions covered, token totals, top commands, decision and reason, what to check next cycle. No raw output. Create the registry from [AUTOMATION_REGISTRY.md](AUTOMATION_REGISTRY.md) only when there is something to register.

Tell the user the report path, the largest avoidable cost, what changed and what is still unproven. In a non-interactive session, list decisions that need the user in the report instead of making them.
