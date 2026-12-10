## Running in Codex

These rules replace anything below that conflicts with them.

- **Tools.** `search` and `read` are shell commands (`rg`, `sed -n`), `execute` is the shell, `edit` is apply_patch. For Jira or a browser, use whichever MCP tools you have. Run independent lookups together.
- **Delegating.** Where the text says the `agent` tool, spawn the named custom agent. If you cannot spawn agents, do a small lookup yourself or return the `CONTEXT REQUEST`.
- **Memory.** `/memories/` does not exist. Without a `Scratch:` line, return `Plan: inline` or `Bundle: inline` results in your reply. Take project facts from AGENTS.md.
- **Asking the user.** There is no `vscode/askQuestions`. End your reply with the questions, each with a recommended default.
