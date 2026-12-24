# Persistent-context audit

Read only the `CLAUDE.md` and `AGENTS.md` files that apply. Start from their diff for the cycle.

Remove or move:

- duplicated, stale or contradictory rules;
- what the code or configuration already shows;
- history and architecture detail, to a document loaded on demand;
- rules for one workflow, to its skill;
- long examples that a short rule replaces;
- instructions that caused needless exploration, subagents or ceremony.

Keep safety constraints, non-obvious environment limits and conventions that cost more to rediscover than to load.

Each rule lives in one file. When both files exist, `CLAUDE.md` should import the other with `@AGENTS.md`: a plain mention does not load it.

Record characters before and after for each edited file, and where moved text went.
