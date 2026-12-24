# Plan template

Copy this file to `PLAN.md` in the same directory when a feature cycle starts (or discuss/edit it with the user first if the feature's phases differ from the default below). `PLAN.md` is the live instance; this file is the reusable shape.

## Fields

```
Feature: <feature-slug>
Chain runs: 0
Max chain runs: <number of unchecked checklist items at creation>
```

- `Chain runs` increments by 1 each time `run-plan-chain.sh` invokes `claude -p` for a checklist item. Reset to 0 when the checklist empties or a new feature overwrites the plan.
- `Max chain runs` is the safety cap. Set it equal to the number of unchecked checklist items at plan-creation time (not a fixed default) — one chain run per remaining item, no slack. `run-plan-chain.sh` refuses to continue once `Chain runs >= Max chain runs` — stops without invoking `claude -p` again, leaves the plan file as the record of why. If the checklist grows later (a new item added mid-cycle), bump `Max chain runs` by the same amount when adding it. The script reads the cap once at launch, so a bump made during a chain takes effect only when a person starts it again.

## Checklist

One `- [ ] text` line (exactly this format, the script refuses others) per atomizable action — anything that persists something a later action depends on (a PRD file, an issue file, a merged TDD step). Mark the box when the artifact exists on disk, not when it's merely planned.

```
- [ ] to-prd <feature-slug>
- [ ] to-issue <feature-slug> (one per issue the PRD implies)
- [ ] implement issue 01 (tdd)
- [ ] implement issue 02 (tdd)
```

Adjust the phase list per feature — some features skip PRD/issue steps, some need more implementation items. Add a final `context-retrospective for <feature-slug>` item only when the cycle is worth measuring: it costs a session. Keep each item specific enough that a brand-new, non-interactive `claude -p` process with zero prior context can act on it without asking what it means — it cannot ask clarifying questions back.

Start an item with `MANUAL` when only a person can do it (a login, an approval, a purchase): `run-plan-chain.sh` stops there instead of dispatching it.

## Next action

After the last checked item, write the single most precise next step here — this is what gets embedded as the next `claude -p` invocation's prompt:

```
Next: <precise next action>
```

## Whoever is executing the current item

`run-plan-chain.sh` bumps `Chain runs` itself, once, right before invoking `claude -p` for the next item — that field is exclusively the script's to write. Before finishing, the session executing an item must NOT touch the `Chain runs:` line at all (not increment it, not "correct" it, not reset it except in the one case below) — doing so double-counts against `Max chain runs` and makes the cap trigger early. The session must:

1. mark its item `[x]` here in `PLAN.md` without rewording it (a note after the original text is fine);
2. if the item is an issue (`.scratch/<feature-slug>/issues/NN-*.md`), also update that issue file itself: set `Status: done` and check off its own acceptance criteria — `PLAN.md` tracks the chain's progress, but the issue tracker is the actual source of truth (follow the project's own issue-tracker or Definition of Done rules, if it documents any) and nothing else updates it;
3. write the next item's checklist line and the `Next action` field precisely enough for a fresh `claude -p` process with zero prior context to act on without asking clarifying questions;
4. commit everything, including this file and the issue file — `run-plan-chain.sh` refuses to continue on a dirty working tree.

If the checklist is now empty, leave `Chain runs` exactly as `run-plan-chain.sh` last set it and only reset it to 0 as part of that same commit's edit to `Next action` — reset `Next action` to `Next: none`.
