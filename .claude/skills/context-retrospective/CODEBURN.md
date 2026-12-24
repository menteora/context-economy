# Optional codeburn scan

[codeburn](https://github.com/getagentseal/codeburn) is third-party code that reads local session data. Run it only when the user asks, at this pinned version:

```text
npx -y codeburn@0.9.29 optimize --period today --provider <provider>
```

Use the provider of the tool that did the work; `npx -y codeburn@0.9.29 doctor` lists those it detects. If it fails, record that and stop.

Its findings are suggestions. Never pass `--apply` or make an equivalent edit without showing the user the exact change and getting approval. To upgrade, change the version here on purpose, after reading the release notes.
