# Automation registry

Project data for the `context-retrospective` skill, which holds the procedure and thresholds.

Status: `observe` (noticed, not measured enough), `planned` (selected), `active` (implemented, and total tokens per completed task fell), `retired` (no longer worthwhile; record why).

## Registry

Characters are those Claude received, before and after the tool.

`Missed reuse` counts cycles where an ad-hoc command was run although the tool covers it.

| Tool | Status | Purpose | Chars before | Chars after | Tokens per task before | Tokens per task after | Missed reuse | Validation |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | --- |

## Candidates

| Pattern / command | Status | First seen | Times observed | Cumulative re-sent chars | Notes |
| --- | --- | --- | ---: | ---: | --- |

## Specialized subagents

| Agent | Status | Model | Task shape covered | Missed reuse | Validation |
| --- | --- | --- | --- | ---: | --- |

### Candidates

| Task shape | Status | First seen | Times observed | Notes |
| --- | --- | --- | ---: | --- |

## Tool entries

One entry per active tool:

- **Command and inputs:**
- **Compact output, and how to get the full output:**
- **Measurement:** command used, runs, characters and tokens per task before and after
- **Validation:** proof that exit codes and failures are preserved
- **Origin:** the retrospective that showed the need
