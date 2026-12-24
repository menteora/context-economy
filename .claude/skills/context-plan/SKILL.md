---
name: context-plan
description: Check whether .scratch/context-plans/PLAN.md exists for the current feature; if not, create it from the template (discussing phases with the user when they diverge from the default). Show the current plan, then tell the user the exact command to delegate the remaining checklist to an iterative chain of non-interactive `claude -p` sessions. Run after context-retrospective when a feature cycle is starting. Can also be invoked explicitly to check status.
---

# Context plan

Bootstraps and reports on `.scratch/context-plans/PLAN.md` — the checklist a feature cycle uses to hand work to a chain of fresh, non-interactive `claude -p` sessions instead of one long interactive conversation. This skill never runs the chain itself: the user decides when to delegate.

Related: [[context-retrospective]] runs immediately before this skill when a feature cycle is starting.

## Plan files

- `.scratch/context-plans/PLAN_TEMPLATE.md` — the reusable shape, one per repo. Discuss/edit with the user the first time a feature's phases don't match the default (PRD → issues → implement+tdd per issue → retrospective).
- `.scratch/context-plans/PLAN.md` — the live instance for the currently active feature. Holds `Feature:`, `Chain runs:`, `Max chain runs:`, the checklist, and the precise next action.

## Steps

1. Read `.scratch/context-plans/PLAN.md`.
2. If `.scratch/context-plans/PLAN_TEMPLATE.md` doesn't exist yet in this project (first time the skill runs here): copy this skill's own [PLAN_TEMPLATE.md](PLAN_TEMPLATE.md) to that path. From then on it belongs to the project, not the skill — edit the project's copy freely as its phases diverge from the default, and don't overwrite it from the skill's copy again.
3. If `PLAN.md` doesn't exist, or says `Feature: none` while a real feature cycle is starting: instantiate it from the project's `PLAN_TEMPLATE.md` — fill in the actual checklist for this feature, discussing phase names with the user if they diverge from the template's default shape. Set `Max chain runs` equal to the number of unchecked checklist items just written (not the template's placeholder) — one run per remaining item. Commit it.
4. Show the plan's current content to the user (checklist state and the `Next action` field) — don't just say it exists, print it.
5. If `scripts/agent-tools/run-plan-chain.sh` doesn't exist in this project: copy this skill's [scripts/run-plan-chain.sh](scripts/run-plan-chain.sh) there, keep it executable, then follow "Discoverability" in [[context-retrospective]] to add its row to `scripts/agent-tools/README.md` and check the `SessionStart` hook. Commit these files: the script refuses a dirty tree and needs a git repository. If the project already has its own version, leave it and tell the user it may differ.
6. Tell the user the exact command to start or continue delegating:
   - `scripts/agent-tools/run-plan-chain.sh --dry-run` to preview the next step first;
   - `scripts/agent-tools/run-plan-chain.sh` to run the chain to completion;
   - `scripts/agent-tools/run-plan-chain.sh --one-shot` to delegate just the next single item;
   - add `--verify "<command>"` with the project's own test or check command, so that a ticked box is not the only evidence of finished work. It runs after every session, so it must pass between items too;
   - each session stops after 60 minutes unless `--timeout` says otherwise. Arguments after `--` go to claude, for example `-- --max-budget-usd 5` or `-- --allowedTools "Bash(git *)"`;
   - add `--permission-mode <mode>` when the project's settings don't already allow what the items need (edits, tests, `git commit`). Nobody can approve a prompt in `claude -p`, so anything not allowed is denied. Suggest `bypassPermissions` only for an isolated environment.
7. Stop there. Do not launch the script yourself — the user runs it when they've decided they can hand a series of actions to Claude iteratively.

## Who updates the checklist

Not this skill, and not on every checkpoint. Once the chain is running, `run-plan-chain.sh` just reruns `claude -p` for whatever `PLAN.md`'s next unchecked item says. Each of those `claude -p` sessions is responsible for marking its own item `[x]`, writing the next item and `Next action` precisely, and committing before it finishes — see `PLAN_TEMPLATE.md`'s "Whoever is executing the current item" section, which ships with every instantiated plan. `run-plan-chain.sh` itself only tracks `Chain runs` and `sessions.log`, and stops on a dirty tree (before or after a session), an empty or unreadable checklist, the run cap, a `MANUAL` item, a failed or timed-out `claude` call, a failed `--verify` command (it unticks the item), or a session that leaves its item unticked. A failed run that changed nothing is not counted.
