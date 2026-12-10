# PR Review Automation (Bitbucket Pipelines)

Runs the `PR Reviewer` agent on every open pull request, headless, through GitHub Copilot CLI. It starts when a PR is created and again on each push to its source branch, and it posts its findings to the PR.

## How it works

```mermaid
sequenceDiagram
    participant Dev as Developer
    participant BB as Bitbucket
    participant P as Pipelines step
    participant C as Copilot CLI (PR Reviewer)
    participant J as Jira
    Dev->>BB: open PR / push to source branch
    BB->>P: pull-requests trigger
    P->>C: copilot -p "mode: unattended. Review <PR url>" --agent=pr-reviewer
    C->>BB: PR metadata + existing comments
    alt draft, not OPEN, or this head already reviewed
        C-->>P: stop (one-line reason)
    else
        C->>J: ticket + comments (REST)
        C->>C: deterministic checks + review
        C->>BB: inline comments (blockers, majors) + one summary
        C-->>P: RESULT blockers=… major=… posted=…
    end
```

- **Idempotent.** The summary comment ends with `<!-- pr-reviewer head=<commit> -->`. A re-run on the same head stops early. A new push updates that summary instead of adding another, and inline comments that already exist are not posted again.
- **Advisory.** Findings never fail the step, and the agent never approves, declines, or requests changes. The step fails only if the review cannot run. Do not make it a required merge check.
- **Locked down.** `--deny-tool` blocks file writes and `git push`, `commit`, `checkout`, `switch`, `reset`, `rebase`, `merge`, and `stash`. `--allow-url` limits network access to Bitbucket, npm (for Prettier), and your Jira host. Token values are redacted from the log and the transcript.

## Setup

### 1. Enable Pipelines

In the reviewed repository, open **Repository settings → Pipelines → Settings** and turn on **Enable Pipelines**. Copy [`automation/bitbucket-pipelines/bitbucket-pipelines.yml`](../automation/bitbucket-pipelines/bitbucket-pipelines.yml) to the repository root. If the repository already has a `bitbucket-pipelines.yml`, merge in the `definitions` and `pull-requests` sections instead.

### 2. Make the agent available in CI

Pick one of these:

| Option | How |
| --- | --- |
| **A. Install from SwarmDev** (stays in sync) | Push this repository to Bitbucket. Set `SWARMDEV_REPO_URL` to a clone URL the pipeline can read, for example `https://x-token-auth:<repo-access-token>@bitbucket.org/<workspace>/swarmdev.git`, stored as a secured variable. The step then runs `install/install.sh --target copilot`. |
| **B. Commit into the reviewed repo** | Copy `agents/pr-reviewer.agent.md` to `.github/agents/`. Copy these skills to `.github/skills/<name>/`: `bitbucket-pr`, `pr-review-rules`, `dotnet9-csharp13`, `oop-best-practices`, `query-patterns`, `typescript-best-practices`, `angular-ngrx-best-practices`, `angular-ngrx-structure`. Re-copy them whenever they change in SwarmDev. |

### 3. Add repository variables

Add these under **Repository settings → Pipelines → Repository variables**. Mark every token **Secured**.

| Variable | Required | Value |
| --- | --- | --- |
| `COPILOT_GITHUB_TOKEN` | yes | Fine-grained GitHub PAT owned by a **user** (not an organization). On the **Account** permissions tab, add **Copilot Requests**. That user needs a Copilot seat, and the organization policy must allow Copilot CLI. Reviews consume that user's premium requests. |
| `BITBUCKET_ACCESS_TOKEN` | yes | Repository access token (**Repository settings → Access tokens**) with **Repositories: Read** and **Pull requests: Write**. Comments are posted as the token's bot user. |
| `JIRA_BASE_URL` | yes | Your Jira site, for example `https://<site>.atlassian.net`. |
| `JIRA_EMAIL`, `JIRA_API_TOKEN` | yes | A service account's Atlassian API token, with browse permission on the ticket projects. |
| `SWARMDEV_REPO_URL` | option A | See step 2. |
| `PR_REVIEW_MODEL` | no | Copilot CLI model ID. Default `gpt-5.6-terra`. |
| `COPILOT_CLI_VERSION` | no | Pin the npm version of `@github/copilot`. Default `latest`. |

`BITBUCKET_EMAIL` + `BITBUCKET_API_TOKEN` also work in place of `BITBUCKET_ACCESS_TOKEN`, but then comments are posted as that person.

### 4. Verify

Open a small test PR whose title includes its Jira key. Then check:
- The **AI PR review** step log ends with `RESULT blockers=… major=… minor=… nit=… posted=…`.
- The PR has one summary plus inline comments for blockers and majors. Comments omit severity tags and tool diagnostics, and include `Reviewed with GitHub Copilot` in a separate paragraph.
- Pushing again updates the same summary, and re-running the step on an unchanged head stops early.

The step stores `pr-review.md` (the report) and `pr-review-transcript.md` (the full session) as artifacts.

## Limits

- The `node:22` image has no .NET SDK, so the `dotnet format` part of R1 is reported as a manual check. Use an image that includes both Node 22 and the .NET SDK if you need it.
- CI uses the Jira REST API. The Jira MCP server is used only in interactive VS Code sessions.
- Pipelines does not pass secured variables to PRs from forks, so those PRs are not reviewed.
- To force a re-review of the same commit, delete the summary comment and re-run the step.

## Troubleshooting

| Symptom | Cause |
| --- | --- |
| `PR Reviewer agent not found` | Neither `SWARMDEV_REPO_URL` is set nor `.github/agents/pr-reviewer.agent.md` exists. |
| Copilot authentication error | The PAT is missing the **Copilot Requests** permission, is organization-owned, has expired, or the org policy disables Copilot CLI. |
| `401`/`403` from `api.bitbucket.org` | The access token is missing **Pull requests: Write**, or it was created for a different repository. |
| Coverage shows **Cannot determine** | The Jira variables are missing or wrong, or the PR title, branch, and description contain no ticket key. |
| A shell command is denied | A tool the agent needed is not in `--allow-tool`. Add the narrowest `shell(<cmd>:*)` that fits. |
