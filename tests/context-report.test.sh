#!/usr/bin/env bash
# Tests context-report.py on small hand-made transcripts.
set -uo pipefail
SCRIPT="$(cd "$(dirname "$0")/.." && pwd)/.claude/skills/context-retrospective/scripts/context-report.py"
TMP=$(cd "$(mktemp -d)" && pwd -P); trap 'rm -rf "$TMP"' EXIT
fails=0
expect() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails+1)); fi; }
get() { python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); c={x["command"]:x for x in d["commands"]}; print(eval(sys.argv[2]))' "$TMP/out" "$1"; }
export CLAUDE_CONFIG_DIR="$TMP/config"; unset CLAUDE_CODE_SESSION_ID
mkdir -p "$TMP/my_app.x"; cd "$TMP/my_app.x"
P="$CLAUDE_CONFIG_DIR/projects/$(pwd | sed 's/[^A-Za-z0-9]/-/g')"; mkdir -p "$P/s1/subagents"

use() { printf '{"type":"assistant","message":{"id":"%s","usage":{"input_tokens":1,"cache_creation_input_tokens":2,"cache_read_input_tokens":3,"output_tokens":%s},"content":[{"type":"tool_use","id":"%s","name":"%s","input":%s}]}}\n' "$@"; }
result() { printf '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"%s","content":%s}]}}\n' "$@"; }
say() { printf '{"type":"assistant","message":{"id":"%s","usage":{"output_tokens":5},"content":[{"type":"text","text":"hi"}]}}\n' "$1"; }
{
  use m1 1 t1 Bash '{"command":"cd /x && TOKEN=hunter2 git log --all"}'
  use m1 9 t2 Read '{"file_path":"a"}'
  result t1 '"0123456789"'; result t2 '[{"type":"text","text":"1234"},{"type":"image"}]'
  say m2; say m3
  echo '{"type":"system","subtype":"compact_boundary"}'
  say m4; echo 'broken'
} >"$P/s1.jsonl"
{ use a1 1 t9 Bash '{"command":"pytest -q"}'; result t9 '"abc"'; } >"$P/s1/subagents/agent-1.jsonl"
{ say n1; use n2 1 t1 Bash '{"command":"git log"}'; result t1 '"0123456789"'; } >"$P/s2.jsonl"
touch -d '2020-01-01' "$P/s1.jsonl"

"$SCRIPT" --json s1 >"$TMP/out" 2>"$TMP/err"; s=$?
expect "session id is found" '[ $s -eq 0 ]'
expect "subagents are included" '[ "$(get "d[\"transcripts\"], c[\"\$ pytest\"][\"chars\"]")" = "(2, 3)" ]'
expect "a message on several rows counts once" '[ "$(get "d[\"requests\"], d[\"tokens\"][\"output\"]")" = "(5, 25)" ]'
expect "received characters" '[ "$(get "c[\"\$ git log\"][\"chars\"], c[\"Read\"][\"chars\"]")" = "(10, 4)" ]'
expect "re-sent stops at compaction" '[ "$(get "c[\"\$ git log\"][\"reread\"]")" = 20 ]'
expect "broken lines are reported" '[ "$(get "d[\"unreadable_lines\"]")" = 1 ]'
"$SCRIPT" s1 >"$TMP/out"
expect "arguments and output stay out of the report" '! grep -qE "hunter2|0123456789" "$TMP/out"'
"$SCRIPT" --json s1 s2 >"$TMP/out"
expect "a repeated result counts once" '[ "$(get "c[\"\$ git log\"][\"calls\"]")" = 1 ]'
"$SCRIPT" --json >"$TMP/out"
expect "default is the latest session" '[ "$(get "d[\"requests\"]")" = 2 ]'
CLAUDE_CODE_SESSION_ID=s2 "$SCRIPT" --json >"$TMP/out"
expect "the current session is skipped" '[ "$(get "d[\"requests\"]")" = 5 ]'
printf 'fix: a thing: s1\nother: gone\n' >log
"$SCRIPT" --json --chain log >"$TMP/out" 2>"$TMP/err"
expect "chain log is read" '[ "$(get "d[\"requests\"]")" = 5 ]'
expect "missing sessions are named" 'grep -q "not read: .*gone.jsonl" "$TMP/err"'
"$SCRIPT" nothing >"$TMP/out" 2>&1; expect "no transcripts is an error" '[ $? -eq 1 ]'
echo "failures: $fails"; [ "$fails" -eq 0 ]
