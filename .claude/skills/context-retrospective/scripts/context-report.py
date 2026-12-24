#!/usr/bin/env python3
"""Summarise what filled the context of past Claude Code sessions.

Reads the transcripts, prints a short table, never prints command output.
Without arguments it reports on the latest session of this directory other
than the current one. Subagent transcripts are included.
"""
import argparse
import json
import os
import re
import sys
from collections import defaultdict
from pathlib import Path

TOKENS = {
    "input": "input_tokens",
    "cache write": "cache_creation_input_tokens",
    "cache read": "cache_read_input_tokens",
    "output": "output_tokens",
}


def project_dir():
    base = Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home() / ".claude")
    return base / "projects" / re.sub(r"[^A-Za-z0-9]", "-", os.getcwd())


def find_transcripts(args):
    """Main transcripts to read, plus the names that could not be found."""
    if args.transcripts:
        wanted = args.transcripts
    elif args.chain:
        # Each line is "<item>: <uuid>"; items may contain colons.
        with open(args.chain, encoding="utf-8") as log:
            wanted = [l.rsplit(": ", 1)[-1].strip() for l in log if l.strip()]
    else:
        current = os.environ.get("CLAUDE_CODE_SESSION_ID")
        files = [f for f in project_dir().glob("*.jsonl") if f.stem != current]
        files.sort(key=lambda f: f.stat().st_mtime, reverse=True)
        return files[: args.last], []
    found, missing = [], []
    for name in wanted:
        path = Path(name) if name.endswith(".jsonl") else project_dir() / f"{name}.jsonl"
        (found if path.is_file() else missing).append(path)
    return found, missing


def label(name, data):
    """Group key for a tool call: program and subcommand, never the arguments."""
    if name != "Bash":
        return name
    command = re.sub(r"^\s*(cd\s+\S+\s*(&&|;|\n)\s*)+", "", str(data.get("command", "")))
    words = command.split()
    while words and re.match(r"^[A-Za-z_]\w*=", words[0]):
        words.pop(0)
    if not words:
        return "Bash"
    key = os.path.basename(words[0].rstrip(";"))
    if len(words) > 1 and re.fullmatch(r"[a-z][a-z-]{1,20}", words[1]):
        key += " " + words[1]
    return "$ " + key[:40]


def text_size(content):
    if isinstance(content, str):
        return len(content)
    if isinstance(content, list):
        return sum(len(b.get("text") or "") for b in content if isinstance(b, dict))
    return 0


class Report:
    def __init__(self):
        self.usage = {}  # message id -> usage: one message spans several rows
        self.results = set()
        self.groups = defaultdict(lambda: {"calls": 0, "chars": 0, "reread": 0, "max": 0})
        self.files = self.bad_lines = 0

    def read(self, path):
        labels, pending, requests = {}, [], set()

        def settle():
            for key, size, seen in pending:
                self.groups[key]["reread"] += size * (len(requests) - seen)
            pending.clear()

        with open(path, encoding="utf-8", errors="replace") as rows:
            self.files += 1
            for raw in rows:
                try:
                    row = json.loads(raw)
                except ValueError:
                    self.bad_lines += 1
                    continue
                if not isinstance(row, dict):
                    continue
                if row.get("subtype") == "compact_boundary":
                    settle()  # older results are no longer re-sent
                message = row.get("message")
                if row.get("type") not in ("assistant", "user") or not isinstance(message, dict):
                    continue
                if row["type"] == "assistant" and message.get("id") and message.get("usage"):
                    self.usage[message["id"]] = message["usage"]
                    requests.add(message["id"])
                content = message.get("content")
                for block in content if isinstance(content, list) else []:
                    if not isinstance(block, dict):
                        continue
                    if block.get("type") == "tool_use":
                        labels[block.get("id")] = label(block.get("name", "?"), block.get("input") or {})
                    elif block.get("type") == "tool_result":
                        ref = block.get("tool_use_id")
                        if ref in self.results:
                            continue  # resumed sessions repeat earlier rows
                        self.results.add(ref)
                        size, key = text_size(block.get("content")), labels.get(ref, "?")
                        group = self.groups[key]
                        group["calls"] += 1
                        group["chars"] += size
                        group["max"] = max(group["max"], size)
                        pending.append((key, size, len(requests)))
        settle()

    def summary(self, top):
        ranked = sorted(self.groups.items(), key=lambda g: g[1]["reread"], reverse=True)
        return {
            "transcripts": self.files,
            "requests": len(self.usage),
            "tokens": {n: sum(u.get(f) or 0 for u in self.usage.values()) for n, f in TOKENS.items()},
            "unreadable_lines": self.bad_lines,
            "commands": [{"command": k, **v} for k, v in ranked[:top]],
        }


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("transcripts", nargs="*", help="session ids or .jsonl paths")
    parser.add_argument("--chain", metavar="LOG", help="read the sessions listed in a sessions.log")
    parser.add_argument("--last", type=int, default=1, metavar="N", help="latest N sessions (default 1)")
    parser.add_argument("--top", type=int, default=10, metavar="N", help="commands to list (default 10)")
    parser.add_argument("--json", action="store_true", help="print JSON")
    args = parser.parse_args()

    try:
        paths, missing = find_transcripts(args)
    except OSError as error:
        sys.exit(f"context-report: {error}")
    report = Report()
    for path in paths:
        folder = path.with_suffix("")
        for file in [path, *sorted(folder.rglob("*.jsonl"))]:
            try:
                report.read(file)
            except OSError as error:
                missing.append(file)
                print(f"context-report: {error}", file=sys.stderr)
    for path in missing:
        print(f"context-report: not read: {path}", file=sys.stderr)
    if not report.files:
        sys.exit("context-report: no transcripts found")

    data = report.summary(args.top)
    if args.json:
        print(json.dumps(data, indent=2))
        return
    print(f"{data['transcripts']} transcripts, {data['requests']} requests")
    print("tokens: " + ", ".join(f"{n} {v:,}" for n, v in data["tokens"].items()))
    if data["unreadable_lines"]:
        print(f"unreadable lines skipped: {data['unreadable_lines']}")
    print(f"\n{'command':<44}{'calls':>6}{'received':>11}{'largest':>10}{'re-sent':>14}")
    for c in data["commands"]:
        print(f"{c['command']:<44}{c['calls']:>6}{c['chars']:>11,}{c['max']:>10,}{c['reread']:>14,}")
    print("\nCharacters. received = what Claude got, after Claude Code's own limits."
          "\nre-sent = received x later requests in that session, up to a compaction (estimate).")


if __name__ == "__main__":
    main()
