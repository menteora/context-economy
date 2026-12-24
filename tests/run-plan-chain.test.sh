#!/usr/bin/env bash
# Tests run-plan-chain.sh in throwaway repositories with a fake `claude`.
set -uo pipefail
SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/.claude/skills/context-plan/scripts/run-plan-chain.sh"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
mkdir "$TMP/bin"; fails=0; n=0
cat >"$TMP/bin/claude" <<'F'
#!/usr/bin/env bash
P=.scratch/context-plans/PLAN.md
echo x >>"$CALLS"; printf '%s\n' "$@" >"$CALLS.args"; cat >/dev/null
tick() { awk '!d && /^- \[ \] /{sub(/\[ \]/,"[x]");d=1} {print}' $P >$P.t && mv $P.t $P; }
case "$FAKE" in
  ok) tick; git commit -qam done 2>/dev/null || true ;;
  noop) ;;
  limit) exit 1 ;;
  partial) echo a >part; git add part; git commit -qm part ;;
  dirty) tick; echo a >left ;;
  raise) tick; sed -i.b 's/^Max chain runs:.*/Max chain runs: 99/' $P; rm -f $P.b; echo '- [ ] extra' >>$P; git commit -qam more ;;
  reword) sed -i.b 's/^- \[ \] one$/- [ ] one, reworded/' $P; rm -f $P.b; git commit -qam reword ;;
  note) sed -i.b 's/^- \[ \] one$/- [x] one (see notes)/' $P; rm -f $P.b; git commit -qam note ;;
  reset) tick; sed -i.b 's/^Chain runs:.*/Chain runs: 0/' $P; rm -f $P.b; git commit -qam reset ;;
  slow) exec sleep 20 ;;
esac
F
chmod +x "$TMP/bin/claude"; export PATH="$TMP/bin:$PATH"
setup() { # items...
  n=$((n+1)); cd "$TMP"; mkdir "r$n"; cd "r$n"; git init -q
  git config user.email t@example.com; git config user.name t
  export CALLS="$TMP/calls$n"; : >"$CALLS"
  mkdir -p .scratch/context-plans
  { printf 'Feature: f\nChain runs: 0\nMax chain runs: %s\n\n## Checklist\n\n' "$MAX"
    printf -- '- [ ] %s\n' "$@"
    printf '\n## Next action\n\n```\nNext: do it\n```\n\n## Whoever\nrest\n'; } >.scratch/context-plans/PLAN.md
  [ -z "${IGNORE:-}" ] || echo .scratch >.gitignore
  git add -A; git commit -qm init --allow-empty
}
check() { # name expected-exit expected-calls expected-runs args...
  local name=$1 e=$2 c=$3 r=$4; shift 4
  "$SCRIPT" "$@" >"$TMP/out" 2>&1; local s=$?
  local gc gr; gc=$(wc -l <"$CALLS"); gr=$(sed -n 's/^Chain runs: //p' .scratch/context-plans/PLAN.md)
  if [ "$s $((gc)) $gr" = "$e $c $r" ]; then echo "ok   $name"
  else echo "FAIL $name: exit/calls/runs $s $((gc)) $gr, expected $e $c $r"; cat "$TMP/out"; fails=$((fails+1)); fi
}
expect() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails+1)); fi; }
MAX=3
export FAKE=ok
setup one two three; check "loop completes" 0 3 3
expect "one log line per session" '[ "$(wc -l <.scratch/context-plans/sessions.log)" -eq 3 ]'
expect "tree clean at the end" '[ -z "$(git status --porcelain)" ]'
setup one two; check "one-shot stops after one" 0 1 1 --one-shot
setup one two; check "dry-run calls nothing" 0 0 0 --dry-run
expect "dry-run shows next action" 'grep -q "Next: do it" "$TMP/out"'
expect "dry-run excludes later sections" '! grep -q "^rest" "$TMP/out"'
setup one; check "permission mode accepted" 0 1 1 --permission-mode dontAsk
expect "permission mode reaches claude" 'grep -qx dontAsk "$CALLS.args"'
setup one; mkdir sub; cd sub; "$SCRIPT" --one-shot >/dev/null 2>&1; s=$?; cd ..
expect "works from a subfolder" '[ $s -eq 0 ]'
setup "MANUAL log in" two; check "manual item stops" 2 0 0
setup "translate i manuali"; check "'manuali' is not MANUAL" 0 1 1
MAX=1; setup one two; check "cap stops the chain" 3 1 1; MAX=3
setup one; echo x >new; check "dirty tree refused" 4 0 0
setup one; check "bad argument" 5 0 0 --nope
FAKE=limit; setup one two; check "failure stops, not counted" 6 1 0
FAKE=noop; setup one two; check "unticked item stops, not counted" 7 1 0
FAKE=partial; setup one two; check "partial work is counted" 7 1 1
FAKE=dirty; setup one two; check "leftover files stop the chain" 4 1 1
setup one; check "leftover files on the last item" 4 1 1
setup one two; check "leftover files with one-shot" 4 1 1 --one-shot
FAKE=ok; IGNORE=1; setup one two; check "ignored .scratch works" 0 2 2
FAKE=noop; setup one; check "ignored .scratch, no work" 7 1 0
PLAN=.scratch/context-plans/PLAN.md
FAKE=ok; IGNORE=
setup one; check "unverified completion exits 0" 0 1 1
expect "unverified completion is reported" 'grep -q "not verified" "$TMP/out"'
setup one two; check "passing verification" 0 2 2 --verify "echo v >>'$TMP/verified'"
expect "verification runs after each session" '[ "$(wc -l <"$TMP/verified")" -eq 2 ]'
expect "verified completion has no warning" '! grep -q "not verified" "$TMP/out"'
setup one two; check "failing verification stops" 8 1 1 --verify false
expect "failing verification unticks the item" 'grep -qx -- "- \[ \] one" $PLAN && ! grep -q "\[x\]" $PLAN'
expect "tree clean after failing verification" '[ -z "$(git status --porcelain)" ]'
FAKE=reset; setup one; check "failing verification keeps the run count" 8 1 1 --verify false
FAKE=ok; setup one; check "verification leaving files" 4 1 1 --verify "echo a >junk"
FAKE=raise; MAX=1; setup one; sed -i.b 's/^- \[ \] one$/&\n- [ ] two/' $PLAN; rm -f $PLAN.b; git commit -qam two
"$SCRIPT" >"$TMP/out" 2>&1; s=$?; MAX=3
expect "a session cannot raise the cap" '[ $s -eq 3 ] && [ "$(wc -l <"$CALLS")" -eq 1 ]'
expect "a raised cap is reported" 'grep -q "cap changed from 1 to 99" "$TMP/out"'
FAKE=reword; setup one two; check "reworded item is not completed" 7 1 1
FAKE=note; setup one; check "note on the ticked line is accepted" 0 1 1
FAKE=ok; setup same same; check "identical items" 0 2 2
FAKE=slow; setup one; check "time limit stops a session" 6 1 0 --timeout 1s
expect "time limit is reported" 'grep -q "1s time limit" "$TMP/out"'
FAKE=ok; setup one; check "bad time limit" 5 0 0 --timeout soon
for f in '* [ ] three' '1. [ ] three' '- [] three'; do
  setup one; echo "$f" >>$PLAN; git commit -qam f; check "unreadable item refused: $f" 1 0 0
done
setup one; sed -i.b '/^- \[ \]/d' $PLAN; rm -f $PLAN.b; git commit -qam none; check "plan without items refused" 1 0 0
setup one; printf '#!/bin/sh\nexit 1\n' >.git/hooks/pre-commit; chmod +x .git/hooks/pre-commit
check "failing commit hook" 9 0 0
expect "failing commit hook leaves a clean tree" '[ -z "$(git status --porcelain)" ]'
setup "update MANUAL.md"; check "MANUAL.md is not the tag" 0 1 1
setup "log in (MANUAL)"; check "tag at the end still stops" 2 0 0
setup one; sed -i.b 's/^## Next action$/&\n\nTemplate prose/' $PLAN; rm -f $PLAN.b; git commit -qam p
check "dry-run with template prose" 0 0 0 --dry-run
expect "prose stays out of the prompt" 'grep -q "Next: do it" "$TMP/out" && ! grep -q "Template prose" "$TMP/out"'
setup one; check "extra claude arguments" 0 1 1 -- --max-budget-usd 5 --allowedTools "Bash(git *)"
expect "extra arguments reach claude" 'grep -qxF "Bash(git *)" "$CALLS.args"'
expect "prompt precedes extra arguments" '[ "$(sed -n 2p "$CALLS.args" | cut -c1-5)" = "Read " ]'
echo "failures: $fails"; [ "$fails" -eq 0 ]
