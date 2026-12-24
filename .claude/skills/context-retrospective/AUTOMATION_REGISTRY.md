# Automation registry

Project data for the `context-retrospective` skill, which holds the procedure and thresholds.

Status: `observe` (noticed, not measured enough), `planned` (selected), `active` (implemented and measured), `retired` (no longer worthwhile; record why).

Last full persistent-context audit: none

## Registry

`Missed reuse` counts cycles where an ad-hoc command was run although the tool covers it.

| Tool | Status | Purpose | Original chars | Provided chars | Context kept | Reduction | Missed reuse | Validation |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | --- |

## Candidates

| Pattern / command | Status | First seen | Times observed | Cumulative avoidable chars | Notes |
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
- **Measurement:** command used, runs, original and provided characters
- **Validation:** proof that exit codes and failures are preserved
- **Origin:** the retrospective that showed the need
