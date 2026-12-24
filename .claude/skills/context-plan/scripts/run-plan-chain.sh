#!/usr/bin/env bash
# Run one fresh `claude -p` session per unchecked item in
# .scratch/context-plans/PLAN.md. Installed by the context-plan skill.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: run-plan-chain.sh [--dry-run | --one-shot] [--permission-mode MODE]

Runs `claude -p` for the next unchecked checklist item, then repeats until the
checklist is empty. Each run is a new session; its id goes to sessions.log.

  --dry-run               show the next item and its prompt, run nothing
  --one-shot              run one item, then stop
  --permission-mode MODE  passed to claude; without it, project settings apply.
                          Nobody can answer prompts here: a call that is not
                          allowed is denied. bypassPermissions removes every
                          check, so use it only in an isolated environment.

It stops when an item is tagged MANUAL, the run cap is reached, the working
tree is dirty, claude fails, or a session ends without ticking its item.
A run that fails without changing anything is not counted against the cap.

Exit codes: 0 done, 1 no plan or invalid plan, 2 MANUAL item, 3 cap reached,
4 dirty tree, 5 bad arguments, 6 claude failed, 7 item not completed
EOF
}

die() { local code=$1; shift; echo "run-plan-chain: $*" >&2; exit "$code"; }

MODE=loop
CLAUDE_ARGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) MODE=dry-run ;;
    --one-shot) MODE=one-shot ;;
    --permission-mode)
      [ $# -ge 2 ] || die 5 "--permission-mode needs a value"
      CLAUDE_ARGS+=(--permission-mode "$2"); shift ;;
    --help|-h) usage; exit 0 ;;
    *) die 5 "unknown argument '$1' (see --help)" ;;
  esac
  shift
done

ROOT=$(git rev-parse --show-toplevel 2>/dev/null) || die 1 "not a git repository"
cd "$ROOT"
PLAN=.scratch/context-plans/PLAN.md
LOG=.scratch/context-plans/sessions.log
[ -f "$PLAN" ] || die 1 "no plan at $PLAN, run the context-plan skill first"

field() { sed -nE "s/^$1:[[:space:]]*([0-9]+).*/\1/p" "$PLAN" | head -n 1; }
next_line() { grep -m1 -E '^[[:space:]]*- \[ \] ' "$PLAN" || true; }
next_action() {
  awk '/^## /{on=($0 ~ /^## Next action/); next} on && !/^```/ && NF' "$PLAN"
}
set_runs() {
  local tmp; tmp=$(mktemp)
  sed -E "s/^Chain runs:.*/Chain runs: $1/" "$PLAN" >"$tmp"
  cat "$tmp" >"$PLAN"; rm -f "$tmp"
}
# Commit only the plan files; nothing to commit when .scratch is git-ignored.
commit_plan() {
  git check-ignore -q "$PLAN" && return 0
  local files=("$PLAN")
  if [ -f "$LOG" ] && ! git check-ignore -q "$LOG"; then files+=("$LOG"); fi
  git add -- "${files[@]}"
  git commit -q -m "$1" -- "${files[@]}"
}

while true; do
  line=$(next_line)
  if [ -z "$line" ]; then echo "run-plan-chain: checklist complete"; exit 0; fi
  item=${line#*\[ \] }
  runs=$(field 'Chain runs'); max=$(field 'Max chain runs')
  if [ -z "$runs" ] || [ -z "$max" ]; then
    die 1 "'Chain runs' and 'Max chain runs' must be numbers in $PLAN"
  fi

  if grep -qE '(^|[^[:alnum:]_])MANUAL([^[:alnum:]_]|$)' <<<"$item"; then
    die 2 "needs a person: $item. Do it, tick it in $PLAN, commit, run again"
  fi
  [ "$runs" -lt "$max" ] || die 3 "Chain runs ($runs) reached Max chain runs ($max)"

  action=$(next_action)
  prompt="Read $PLAN and complete exactly one checklist item: $item

Next action recorded in the plan:
${action:-none}

Rules:
- Follow the plan's section 'Whoever is executing the current item'.
- Where scripts/agent-tools/README.md lists a script for a command, use the script.
- Open only the files this item needs and make the smallest change that completes it.
- This session is non-interactive: nobody can answer questions. If you are blocked, leave the item unticked and say why.
- Run every command in the foreground, tests included, and wait for the result.
- Before finishing, tick the item and commit everything."

  if [ "$MODE" = dry-run ]; then
    echo "run-plan-chain: [dry-run] run $((runs + 1))/$max"
    [ -z "$(git status --porcelain)" ] || echo "run-plan-chain: [dry-run] a real run would refuse: working tree is dirty"
    echo "command: claude -p --session-id <new uuid> ${CLAUDE_ARGS[*]:-}"
    printf 'prompt:\n%s\n' "$prompt"
    exit 0
  fi

  if [ -n "$(git status --porcelain)" ]; then
    git status --short >&2
    die 4 "working tree is dirty, commit or stash first"
  fi

  session=$(uuidgen 2>/dev/null || cat /proc/sys/kernel/random/uuid)
  set_runs $((runs + 1))
  echo "$item: $session" >>"$LOG"
  commit_plan "context-plan: start chain run $((runs + 1))"
  head_before=$(git rev-parse HEAD)
  plan_before=$(cksum <"$PLAN")

  echo "run-plan-chain: run $((runs + 1))/$max: $item (session $session)"
  status=0
  claude -p --session-id "$session" ${CLAUDE_ARGS[@]+"${CLAUDE_ARGS[@]}"} "$prompt" </dev/null || status=$?

  if [ "$status" -ne 0 ] || grep -qxF -- "$line" "$PLAN"; then
    # Usage limits and denied permissions end here. Without this stop, every
    # remaining run would be spent on the same item.
    if [ "$(git rev-parse HEAD)" = "$head_before" ] && [ -z "$(git status --porcelain)" ] \
      && [ "$(cksum <"$PLAN")" = "$plan_before" ]; then
      set_runs "$runs"
      commit_plan "context-plan: chain run $((runs + 1)) made no changes, not counted"
      echo "run-plan-chain: no changes made, run not counted" >&2
    fi
    [ "$status" -eq 0 ] || die 6 "claude exited with $status on: $item"
    die 7 "session ended without ticking: $item (session $session)"
  fi

  if [ "$MODE" = one-shot ]; then echo "run-plan-chain: one item done"; exit 0; fi
done
