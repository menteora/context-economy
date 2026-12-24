#!/usr/bin/env bash
# Run one fresh `claude -p` session per unchecked item in
# .scratch/context-plans/PLAN.md. Installed by the context-plan skill.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: run-plan-chain.sh [--dry-run | --one-shot] [--verify CMD]
                         [--timeout DURATION] [--permission-mode MODE]
                         [-- CLAUDE_ARGS...]

Runs `claude -p` for the next unchecked checklist item, then repeats until the
checklist is empty. Each run is a new session; its id goes to sessions.log.

  --dry-run               show the next item and its prompt, run nothing
  --one-shot              run one item, then stop
  --verify CMD            shell command run after every session, for example the
                          test suite. If it fails, the item is unticked and the
                          chain stops. Without it, a ticked box is all the
                          evidence there is that the work was done.
  --timeout DURATION      limit for each session and each verification, in
                          timeout(1) format (default 60m, 0 for no limit)
  --permission-mode MODE  passed to claude; without it, project settings apply.
                          Nobody can answer prompts here: a call that is not
                          allowed is denied. bypassPermissions removes every
                          check, so use it only in an isolated environment.
  -- CLAUDE_ARGS...       everything after -- is passed to claude, for example
                          -- --max-budget-usd 5 --allowedTools "Bash(git *)"

It stops when an item is tagged MANUAL, the run cap is reached, the working
tree is dirty before or after a session, claude fails, verification fails, or a
session ends without ticking its item. The cap is read once at launch: a session
that raises it in the plan does not extend the current chain.
A run that fails without changing anything is not counted against the cap.

Exit codes: 0 done, 1 no plan or invalid plan, 2 MANUAL item, 3 cap reached,
4 dirty tree, 5 bad arguments, 6 claude failed or timed out, 7 item not
completed, 8 verification failed, 9 could not commit the plan
EOF
}

say() { echo "run-plan-chain: $*"; }
die() { local code=$1; shift; say "$@" >&2; exit "$code"; }

MODE=loop
VERIFY=
LIMIT=60m
LIMIT_SET=
CLAUDE_ARGS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) MODE=dry-run ;;
    --one-shot) MODE=one-shot ;;
    --verify)
      [ -n "${2:-}" ] || die 5 "--verify needs a command"
      VERIFY=$2; shift ;;
    --timeout)
      [[ "${2:-}" =~ ^[0-9]+[smhd]?$ ]] || die 5 "--timeout needs a duration such as 45m"
      LIMIT=$2; LIMIT_SET=1; shift ;;
    --permission-mode)
      [ $# -ge 2 ] || die 5 "--permission-mode needs a value"
      CLAUDE_ARGS+=(--permission-mode "$2"); shift ;;
    --help|-h) usage; exit 0 ;;
    --) shift; CLAUDE_ARGS+=("$@"); break ;;
    *) die 5 "unknown argument '$1' (see --help)" ;;
  esac
  shift
done

# --foreground keeps Ctrl-C working while a session runs.
LIMITER=()
if [[ ! "$LIMIT" =~ ^0+[smhd]?$ ]]; then
  if command -v timeout >/dev/null; then LIMITER=(timeout --foreground -k 30 "$LIMIT")
  elif command -v gtimeout >/dev/null; then LIMITER=(gtimeout --foreground -k 30 "$LIMIT")
  elif [ -n "$LIMIT_SET" ]; then die 5 "--timeout needs timeout(1) from GNU coreutils"
  else say "timeout(1) not found, sessions have no time limit" >&2
  fi
fi
limited() { ${LIMITER[@]+"${LIMITER[@]}"} "$@"; }

ROOT=$(git rev-parse --show-toplevel 2>/dev/null) || die 1 "not a git repository"
cd "$ROOT"
PLAN=.scratch/context-plans/PLAN.md
LOG=.scratch/context-plans/sessions.log
[ -f "$PLAN" ] || die 1 "no plan at $PLAN, run the context-plan skill first"
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT

field() { sed -nE "s/^$1:[[:space:]]*([0-9]+).*/\1/p" "$PLAN" | head -n 1; }
next_line() { grep -m1 -E '^[[:space:]]*- \[ \] ' "$PLAN" || true; }
# Open checkboxes next_line cannot see, such as "* [ ]", "1. [ ]" or "- []".
unreadable_items() {
  grep -nE '^[[:space:]]*([-*+]|[0-9]+[.)])[[:space:]]*\[[[:space:]]*\]' "$PLAN" \
    | grep -vE '^[0-9]+:[[:space:]]*- \[ \] ' || true
}
# The fenced block of "Next action" if there is one, else the whole section.
next_action() {
  awk '/^## /{on=($0 ~ /^## Next action/); next}
    !on {next}
    /^```/ {fence=!fence; next}
    NF {all=all $0 "\n"; if (fence) code=code $0 "\n"}
    END {printf "%s", (code != "" ? code : all)}' "$PLAN"
}
dirty() { [ -n "$(git status --porcelain)" ]; }

# items open|done LINE: count the lines for this item in that state. A ticked
# line may carry a note after the original text.
# items reopen LINE: print the plan with the last ticked match unticked.
items() {
  OP=$1 LINE=$2 awk '
    function rtrim(s) { sub(/[[:space:]]+$/, "", s); return s }
    BEGIN { op=ENVIRON["OP"]; want=rtrim(ENVIRON["LINE"]) }
    { text[NR]=$0 }
    rtrim($0) == want { open++ }
    /^[[:space:]]*- \[[xX]\] / {
      s=$0; sub(/\[[xX]\]/, "[ ]", s)
      if (index(s, want) == 1 && substr(s, length(want)+1, 1) !~ /[[:alnum:]_]/) { done++; last=NR }
    }
    END {
      if (op == "open") print open+0
      else if (op == "done") print done+0
      else for (i=1; i<=NR; i++) print (i == last ? want : text[i])
    }' "$PLAN"
}
set_runs() {
  sed -E "s/^Chain runs:.*/Chain runs: $1/" "$PLAN" >"$WORK/new"
  cat "$WORK/new" >"$PLAN"
}
# Commit only the plan files; nothing to commit when .scratch is git-ignored.
commit_plan() {
  git check-ignore -q "$PLAN" && return 0
  local files=("$PLAN")
  if [ -f "$LOG" ] && ! git check-ignore -q "$LOG"; then files+=("$LOG"); fi
  git add -- "${files[@]}" && git commit -q -m "$1" -- "${files[@]}"
}
# Undo the bookkeeping of a run that never started.
restore_plan() {
  cat "$WORK/plan" >"$PLAN"
  if [ -f "$WORK/log" ]; then cat "$WORK/log" >"$LOG"; else rm -f "$LOG"; fi
  git check-ignore -q "$PLAN" || git reset -q -- "$PLAN" "$LOG" 2>/dev/null || true
}

runs=$(field 'Chain runs'); max=$(field 'Max chain runs')
if [ -z "$runs" ] || [ -z "$max" ]; then
  die 1 "'Chain runs' and 'Max chain runs' must be numbers in $PLAN"
fi

while true; do
  bad=$(unreadable_items)
  [ -z "$bad" ] || die 1 "checklist items must look like '- [ ] text', fix in $PLAN:"$'\n'"$bad"
  line=$(next_line)
  if [ -z "$line" ]; then
    grep -qE '^[[:space:]]*- \[[xX]\] ' "$PLAN" || die 1 "no checklist items found in $PLAN"
    say "checklist complete$([ -n "$VERIFY" ] || echo ' (work not verified, see --verify)')"
    exit 0
  fi
  item=${line#*\[ \] }

  # The tag, not a file name such as MANUAL.md.
  if grep -qE '(^|[^[:alnum:]_./-])MANUAL([^[:alnum:]_./-]|[.]?$|[.][[:space:]])' <<<"$item"; then
    die 2 "needs a person: $item. Do it, tick it in $PLAN, commit, run again"
  fi
  if [ "$runs" -ge "$max" ]; then
    now=$(field 'Max chain runs')
    [ "$now" = "$max" ] || say "the plan's cap changed from $max to ${now:-nothing} during this chain, review it before running again" >&2
    die 3 "Chain runs ($runs) reached Max chain runs ($max)"
  fi
  run=$((runs + 1))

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
- Before finishing, tick the item without rewording it and commit everything."

  if [ "$MODE" = dry-run ]; then
    say "[dry-run] run $run/$max"
    ! dirty || say "[dry-run] a real run would refuse: working tree is dirty"
    echo "command: claude -p <prompt> --session-id <new uuid> ${CLAUDE_ARGS[*]:-}"
    echo "time limit: $LIMIT"
    echo "verify: ${VERIFY:-none}"
    printf 'prompt:\n%s\n' "$prompt"
    exit 0
  fi

  if dirty; then
    git status --short >&2
    die 4 "working tree is dirty, commit or stash first"
  fi

  session=$(uuidgen 2>/dev/null || cat /proc/sys/kernel/random/uuid)
  cat "$PLAN" >"$WORK/plan"
  rm -f "$WORK/log"; [ ! -f "$LOG" ] || cat "$LOG" >"$WORK/log"
  set_runs "$run"
  echo "$item: $session" >>"$LOG"
  if ! commit_plan "context-plan: start chain run $run"; then
    restore_plan
    die 9 "could not commit $PLAN (a git hook?), plan restored, no session started"
  fi
  head_before=$(git rev-parse HEAD)
  plan_before=$(cksum <"$PLAN")
  open_before=$(items open "$line"); done_before=$(items done "$line")

  say "run $run/$max: $item (session $session)"
  status=0
  # The prompt comes first: --allowedTools takes a list and would swallow it.
  limited claude -p "$prompt" --session-id "$session" \
    ${CLAUDE_ARGS[@]+"${CLAUDE_ARGS[@]}"} </dev/null || status=$?

  # Compare counts, so that rewording the item is not taken for completing it.
  ticked=
  if [ "$(items open "$line")" -lt "$open_before" ] \
    && [ "$(items done "$line")" -gt "$done_before" ]; then ticked=1; fi

  if [ "$status" -ne 0 ] || [ -z "$ticked" ]; then
    # Usage limits and denied permissions end here. Without this stop, every
    # remaining run would be spent on the same item.
    if [ "$(git rev-parse HEAD)" = "$head_before" ] && ! dirty \
      && [ "$(cksum <"$PLAN")" = "$plan_before" ]; then
      set_runs "$runs"
      commit_plan "context-plan: chain run $run made no changes, not counted" \
        || say "could not commit $PLAN, commit it by hand" >&2
      say "no changes made, run not counted" >&2
    fi
    if [ ${#LIMITER[@]} -gt 0 ] && { [ "$status" -eq 124 ] || [ "$status" -eq 137 ]; }; then
      die 6 "session stopped, probably by the $LIMIT time limit (exit $status), on: $item"
    fi
    [ "$status" -eq 0 ] || die 6 "claude exited with $status on: $item"
    die 7 "session ended without ticking, or reworded: $item (session $session)"
  fi

  if dirty; then
    git status --short >&2
    die 4 "session ticked its item but left uncommitted changes: $item (session $session)"
  fi

  if [ -n "$VERIFY" ]; then
    say "verifying: $VERIFY"
    status=0
    limited bash -c "$VERIFY" </dev/null || status=$?
    if [ "$status" -ne 0 ]; then
      items reopen "$line" >"$WORK/reopened"
      cat "$WORK/reopened" >"$PLAN"
      set_runs "$run"
      commit_plan "context-plan: verification failed, item reopened" \
        || say "could not commit $PLAN, commit it by hand" >&2
      die 8 "verification exited with $status, item unticked: $item (session $session). Before retrying, check 'Next action' and 'Max chain runs' in $PLAN"
    fi
    if dirty; then
      git status --short >&2
      die 4 "the verification command left files behind, ignore or remove them"
    fi
  fi

  runs=$run
  if [ "$MODE" = one-shot ]; then
    say "one item done$([ -n "$VERIFY" ] || echo ' (work not verified, see --verify)')"
    exit 0
  fi
done
