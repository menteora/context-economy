---
name: context-retrospective
description: Review a completed work cycle to reduce Claude Code context. Perform a lightweight check for CLAUDE.md and AGENTS.md changes or instruction-related friction, run a full persistent-context audit only when triggered, then identify verbose command output and repeated deterministic work worth converting into measured repository scripts.
---

# Context retrospective

Run at the end of a feature cycle, after repeated friction, or when a task consumed much more context than expected.

Related: run this skill immediately before [[context-plan]] at each cycle boundary.

The primary goal is to reduce avoidable context without spending context on unnecessary analysis. The secondary goal is to reduce the largest avoidable command output, whether repeated or produced once.

## Analysis storage

Store every retrospective analysis under:

```text
.scratch/context-retrospectives/
```

Use one Markdown file per completed cycle:

```text
.scratch/context-retrospectives/YYYY-MM-DD-<initiative-or-session>.md
```

Examples:

```text
.scratch/context-retrospectives/2026-07-16-reminder-recurrence.md
.scratch/context-retrospectives/2026-07-16-session.md
```

Use the initiative name when the cycle belongs to a PRD or feature. Use `session` when no initiative exists. If the same name is used more than once on the same day, append `-02`, `-03`, and so on.

These analysis files are the historical record of observations, measurements and decisions. Do not store completed retrospective reports inside the skill directory — the skill directory holds only the reusable, project-agnostic procedure. The automation registry (`.scratch/context-retrospectives/automation-registry.md`) lives alongside the reports for the same reason: it is project-specific, growing state, not part of the procedure. If it doesn't exist yet, create it from [AUTOMATION_REGISTRY.md](AUTOMATION_REGISTRY.md).

Raw command output must not be copied into the analysis report. When detailed output must be retained, save it under:

```text
.scratch/context-retrospectives/raw/<report-name>/
```

The report should reference the raw file path and include only character counts and the minimum useful diagnostic excerpt.

## 1. Decide whether a persistent-context audit is needed

Always perform a lightweight trigger check before reading `CLAUDE.md` or `AGENTS.md` in full.

Run a full audit only when at least one trigger is present:

- an applicable `CLAUDE.md` or `AGENTS.md` changed during the cycle;
- a new skill, workflow or agent convention was introduced;
- the cycle exposed a duplicated, stale, contradictory or missing persistent instruction;
- an instruction caused unnecessary exploration, file reads, subagents, tool calls or ceremony;
- the same repository rule had to be rediscovered or clarified repeatedly;
- five retrospectives have been completed since the last full audit.

Use the cheapest available evidence first, such as the current diff, file history and observations already recorded during the cycle. Do not read the files in full merely to confirm that nothing changed.

If no trigger is present, record:

```text
Persistent-context audit: skipped
Reason: no file changes, instruction-related friction or periodic trigger
```

Then continue directly to verbose-output analysis.

## 2. Run the full persistent-context audit when triggered

Inspect only the applicable repository-level or nested `CLAUDE.md` and `AGENTS.md` files.

Identify:

- duplicated instructions;
- implementation history or architecture detail that should be loaded on demand;
- workflow-specific rules that belong in a skill;
- obsolete or contradictory guidance;
- long examples replaceable by a short rule or pointer;
- information cheaply discoverable from code or configuration;
- instructions that caused unnecessary exploration, subagents or ceremony.

Preserve short safety constraints, non-obvious environment limitations and conventions whose rediscovery would cost more than keeping them.

When both files exist, assign each detailed rule one source of truth and use only a brief pointer in the other file.

For each edited file record:

```text
File:                       <path>
Characters before:          <count>
Characters after:           <count>
Characters removed:         <count>
Context retained:           <percentage>%
Persistent context reduced: <percentage>%
Moved to on-demand docs:     <paths or none>
```

Record the date or report path of the full audit so the five-retrospective periodic trigger can be evaluated later.

## 3. Rank verbose outputs

Review commands and outputs observed during the cycle. Include both repeated commands and a single exceptionally verbose command.

Rank candidates by:

```text
Avoidable characters = raw output characters - compact output characters
```

Track command, execution count, cumulative raw characters, expected compact characters, avoidable characters, reduction percentage and diagnostic risk.

A single large pytest run, Docker log or diff may rank above several small repeated commands.

Before ranking, cross-check each candidate against `.scratch/context-retrospectives/automation-registry.md`:

- **Already has an active tool?** If an `active` row already covers this command and an ad-hoc equivalent was run instead this cycle, increment that row's `Missed reuse` counter. A rising counter signals a discoverability problem (verify the `SessionStart` hook and `scripts/agent-tools/README.md` are actually loading), not a reason to build a second tool.
- **Matches a known candidate?** If the Candidates table already has a row for the same underlying command/purpose, increment its `Times observed` and add this cycle's avoidable characters to `Cumulative avoidable chars` instead of logging a fresh row.
- **New?** Add a new Candidates row (`Times observed = 1`) for anything that doesn't match an existing tool or candidate.

### 3a. Include subagent and workflow transcripts when the cycle used them

Subagent and workflow work happens outside the main session's visible history, so step 3 misses it unless you deliberately pull it in. Do this only when the cycle actually delegated significant work to `Agent` or `Workflow` — skip it for cycles that ran entirely in the main session.

- **`Agent` subagents:** the tool result for each non-fork call includes a transcript/output location; a `fork` call's result includes an `output_file`. Reading a fork's `output_file` normally defeats the purpose of forking (see the tool's "don't peek" guidance) — but a retrospective is exactly the deliberate exception: you are closing out the cycle, not racing the fork's result. Skim it only for repeated or verbose commands, not for the substantive findings.
- **`Workflow` runs:** read `journal.jsonl` in the run's transcript directory. It records each `agent()` call's prompt and return value, which is usually enough to spot a command pattern repeated across many agents without opening every per-agent transcript.
- Fold anything found into the same step 3 ranking — a command run identically by 20 workflow agents is a stronger automation candidate than the same command run once in the main session, so weight cumulative avoidable characters accordingly.
- If subagent/workflow transcripts are unavailable (e.g. a remote or worktree agent already cleaned up), note the gap in the report rather than reconstructing it from memory.

### 3b. Include `claude -p` chain sessions when [[context-plan]] delegated to one

`run-plan-chain.sh` runs each checklist item as an independent `claude -p --session-id <uuid>` process — a real separate session, not a subagent, so step 3 misses it the same way it misses Agent/Workflow work unless pulled in deliberately.

- Read `.scratch/context-plans/sessions.log` if it exists. Each line is `<item>: <uuid>`.
- For entries covering this cycle, the transcript is `~/.claude/projects/<project-dir>/<uuid>.jsonl`, where `<project-dir>` is the working directory with every `/` replaced by `-` (e.g. `/home/ubuntu/devcontainer-projects/taskforce` → `-home-ubuntu-devcontainer-projects-taskforce`). Skim it the same way as a fork's `output_file`: only for repeated or verbose commands, not substantive findings.
- While skimming, also check whether each session used the scripts already registered in `scripts/agent-tools/README.md` where applicable, or ran an ad-hoc equivalent instead. Treat a missed reuse here the same as the step 3 cross-check: increment that script's `Missed reuse` counter in `automation-registry.md` rather than proposing a new tool.
- Fold anything found into the same step 3 ranking.
- `sessions.log` only covers items run after the session-id tracking was added — earlier items in the same plan (run before the fix existed) have no recoverable transcript. Note that gap explicitly rather than guessing at what happened.

## 3c. Consider lower-tier subagent delegation

Alongside script automation, review the cycle for tasks that ran on a full-cost model (main loop or a default-tier `Agent` call) but were mechanical enough — bounded, low-reasoning, high-repetition — to run on a cheaper model instead (e.g. `haiku` via the `model` override or a dedicated agent definition).

Look for:

- repeated calls with near-identical prompts/shape (e.g. "summarize this file", "extract X from Y", "format/translate this list") that don't need the main-loop model's reasoning tier;
- `Agent` calls that used the default/general-purpose type for a narrow, well-specified task;
- any task in this cycle where a smart-colleague briefing would have been overkill because the instructions could be fully mechanical.

Do not flag tasks that require judgment calls, ambiguous scoping, or synthesis across context the smaller model wouldn't reliably hold — a wrong economization here costs more in redone work than it saves.

Cross-check against the `## Specialized subagents` section of `.scratch/context-retrospectives/automation-registry.md` the same way as script candidates: increment `Times observed` on an existing candidate row instead of duplicating it, and flag `Missed reuse` if an `active` specialized agent already covers this task shape but a default-tier agent was used instead.

## 4. Decide whether to automate

Before proposing a new script, re-confirm it isn't already covered — the cross-check above should have surfaced this, but also check `retired` rows: they record *why* a prior attempt stopped being worthwhile, and that reason may still apply. Don't recreate a tool for a reason already rejected there.

Create or extend a script only when it is deterministic, parameterized, testable, returns a useful exit code and can preserve the information needed to diagnose success or failure.

For an output-reduction script, implement it only when representative evidence predicts or demonstrates a reduction greater than 50 percent.

Repetition is useful evidence but is not mandatory when one execution produces substantial avoidable context.

Do not create a script when a command flag, a short instruction or a documentation correction solves the problem more cheaply.

Store scripts under `scripts/agent-tools/`.

Each script must:

- accept explicit arguments;
- print compact output by default;
- provide a deliberate verbose or raw-output-file option;
- preserve command, exit code, summary, failures, relevant error text and minimum useful traceback;
- redact secrets;
- include `--help`;
- have a focused test or reproducible dry run;
- be executable (`chmod +x`) — verify this explicitly, don't assume it; a missing execute bit only surfaces as "permission denied" the next time someone runs it, which the dry run above may not catch if it was invoked via `bash script.sh` instead of `./script.sh`.

### Deciding to create a specialized lower-tier subagent

Create a specialized agent definition (`.claude/agents/<name>.md`, with `model: haiku` or another lower tier in its frontmatter) only when the task shape observed in step 3c is:

- narrow and repeatable (the same kind of request recurs across cycles, not a one-off);
- fully specifiable in a fixed system prompt — no case-by-case judgment the smaller model would get wrong;
- cheap to verify — a wrong output from the smaller model must be easy to catch (format check, small diff, test run), since lower-tier models fail more often on edge cases.

Do not create one for a single occurrence — log it as a candidate (below) and revisit if it recurs. Do not create one just because a task *could* run on a cheaper model if it was actually load-bearing for a nuanced decision this cycle.

Every specialized agent's system prompt must include an explicit token-efficiency directive, the same declaration [[context-reload]] states for its own session-wide "Token efficiency" rule: no delegation to further subagents for work doable directly, terse output, no restating work already done, no re-reading files already read. A lower-tier agent is created specifically to keep a task cheap — an agent definition without this directive undermines the reason it exists.

#### Note (Claude only): `simple-worker` candidate

Internal assessment, not exposed as a standard procedure: when step 3c detects repeated mechanical, easily-verifiable tasks (reference search, repetitive edits, lint/formatting, import updates, simple tests, doc updates) run at full cost, consider this agent as a candidate:

```
---
name: simple-worker
description: Simple, mechanical, easily-verifiable operations.
model: haiku
tools: Read, Grep, Glob, Edit, Bash
---

Perform only simple, well-defined tasks.

You can:
- search for references in the code
- make repetitive edits
- fix lint and formatting
- update imports
- write simple tests
- update documentation

You cannot:
- make architectural decisions
- modify databases or public APIs without explicit instructions
- perform large-scale refactors
- interpret ambiguous requirements

If the task requires non-mechanical decisions, stop and hand it back
to the main agent.
```

Do not create it automatically the first time this pattern is encountered: log it as a candidate in `automation-registry.md` (`## Specialized subagents` section, status `observe`) and create it only if the pattern recurs and remains cheaply verifiable, still following the "Deciding to create a specialized lower-tier subagent" criteria above — including the token-efficiency directive missing from this draft, to be added before activating it.

### Discoverability (required after creating or updating a script)

A script nobody knows about doesn't get reused. After creating or updating a script:

1. Add or update its row in `scripts/agent-tools/README.md` (if it doesn't exist yet, create it from [AGENT_TOOLS_README.md](AGENT_TOOLS_README.md)). One row per script: name, one-line purpose, invocation. **Keep this table short** — it is injected into every session's context (see step 2 below), so verbosity here is a recurring cost, not a one-time one. Keep the file under 10,000 characters: beyond that Claude Code injects only a short preview of the hook's output.
2. Verify a `SessionStart` hook exists in `.claude/settings.json` that prints `scripts/agent-tools/README.md` (e.g. `cat "$CLAUDE_PROJECT_DIR"/scripts/agent-tools/README.md 2>/dev/null || true`). If missing, add it — merge into any existing `hooks.SessionStart` array, don't overwrite other settings. This is what makes the table load automatically at the start of future sessions, without depending on the model remembering to check.
3. Confirm the `context-reload` skill exists (`.claude/skills/context-reload/`) for the case where `/clear` or compaction drops the injected table from context and it needs reloading on demand. If missing, treat that as a separate gap to flag, not something to silently recreate mid-retrospective.

### Cataloguing a specialized subagent (required after creating one)

Unlike scripts, a new `.claude/agents/<name>.md` definition is auto-surfaced to every session by the harness (it appears in the "Available agent types for the Agent tool" system reminder) — there is no README table or `SessionStart` hook to wire up. Still catalogue it the same way scripts are catalogued, so its cost/quality tradeoff stays measured and future retrospectives can find it:

1. Add or update its row under the `## Specialized subagents` section of `.scratch/context-retrospectives/automation-registry.md`: name, model tier, task shape it covers, status (`observe`/`planned`/`active`/`retired`), and a one-line validation note (what confirmed the cheaper model produces acceptably correct output for this task shape).
2. Name the agent for the task shape, not the cycle it came from, so it reads clearly in the "Available agent types" list next to the built-in ones.

## 5. Measure and register

Read `.scratch/context-retrospectives/automation-registry.md` only when evaluating, creating or reviewing an automation.

For every output-reduction script record:

```text
Total original output:   <characters>
Total output provided:    <characters>
Context retained:         <percentage>%
Overall reduction:        <percentage>%
```

Calculate:

```text
Context retained  = output provided / original output * 100
Overall reduction  = (original output - output provided) / original output * 100
```

Across multiple executions, sum original and provided character counts first. Never average per-run percentages.

Update the internal registry in the same commit as the script.

## 6. Additional evaluation: automated waste scan (`codeburn`)

Run once per retrospective, as an independent check on top of the manual analysis in steps 1-5:

```text
npx -y codeburn@latest optimize --period today --provider <provider>
```

Do not hardcode `<provider>` — determine it per run from the AI coding tool that actually produced this cycle's work (this skill and repository are not tied to a single tool). When unsure, run `npx -y codeburn@latest doctor` to see which providers `codeburn` detects on this machine and pick the one matching this cycle. If more than one plausibly matches and it isn't obvious from context, ask the user which provider to use rather than guessing.

- If the command fails (non-zero exit, no data for the period, `npx` unable to resolve the package, etc.), record the failure in the report and stop this step — do not retry with a different period/provider or fall back to guessing without asking the user.
- If it succeeds, review the reported findings:
  - for each `high`-severity finding that is realistically fixable — an unambiguous, low-risk, config-class change — apply it (e.g. `codeburn optimize --apply --only <id> --yes`, or the equivalent manual edit) and record what changed;
  - for each `high`-severity finding that requires a judgment call (ambiguous tradeoff, touches shared/production behavior, not clearly reversible), stop and ask the user how to proceed instead of applying it unilaterally;
  - medium/low-severity findings are informational only here — do not act on them.
- Record in the report: the command run, exit status, count of findings by severity, and which high findings were fixed vs. deferred to the user.

## Retrospective report contents

Create the report in `.scratch/context-retrospectives/` and include:

- cycle or initiative name, date and relevant branch or commit;
- persistent-context trigger check and whether the full audit ran or was skipped;
- full audit measurements only when the audit ran;
- verbose-command ranking;
- selected automation candidate or reason for observing or rejecting it;
- measured output reduction;
- `codeburn optimize` outcome (ran/skipped/failed) and any high-severity fixes applied or deferred to the user;
- repository changes;
- one concrete next-cycle rule;
- paths to any retained raw outputs.

Keep the report under roughly 700 words, excluding compact measurement tables. Do not copy raw logs into it.

End by reporting only:

- the report path;
- whether the persistent-context audit ran or was skipped and why;
- the largest avoidable persistent-context cost, when measured;
- changes made to `CLAUDE.md` or `AGENTS.md`, when applicable;
- the command with the largest avoidable output;
- the automation selected, if any;
- measured character reduction;
- the `codeburn optimize` outcome and any high-severity fixes applied or deferred;
- validation performed.
