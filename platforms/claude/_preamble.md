## Running in Claude Code

These rules replace anything below that conflicts with them.

- **Tools.** `search` is Grep and Glob, `execute` is Bash (always set its `timeout`), `web` is WebFetch. For Jira or a database, use whichever MCP tools you have. Issue independent calls in one message.
- **Skills.** Skills preloaded at startup are already in your context; do not load them again. Load any other with the Skill tool.
- **Asking the user.** If you have `AskUserQuestion`, use it where the text says `vscode/askQuestions`. Otherwise finish what you can, then end your reply with `Questions:`, each with options and a recommended default. You will be resumed with the answers.
- **Todo lists.** Skip these instructions if you have no todo tool.
