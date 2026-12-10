---
name: bitbucket-pr
description: "Fetch a Bitbucket Cloud pull request from its URL (title, description, branches, diffstat, unified diff, existing comments), read changed files at the PR's source commit through a local git clone, extract the linked Jira key, and post general or inline review comments back to the PR. Use when reviewing, summarizing, or commenting on a bitbucket.org pull request."
user-invocable: false
disable-model-invocation: false
---

# Bitbucket Cloud Pull Requests

Read a PR through the Bitbucket Cloud REST API 2.0 and read full file contents through a local clone. Never print, echo, or log a token.

## 1. Parse the URL

`https://bitbucket.org/{workspace}/{repo}/pull-requests/{id}[/...]` → `workspace`, `repo`, `id`.
API base: `https://api.bitbucket.org/2.0/repositories/{workspace}/{repo}/pullrequests/{id}`.

For `https://bitbucket.org/example/workspace-repo/pull-requests/123`, the metadata endpoint is `https://api.bitbucket.org/2.0/repositories/example/workspace-repo/pullrequests/123`. The browser path uses `pull-requests`; the API path uses `pullrequests`.

**Required order:** parse the supplied URL, check credential availability (booleans only), then make an authenticated metadata request to that API endpoint. Only after it succeeds may you inspect local Git metadata or fetch branches named in the response.

- Never probe the browser PR URL with curl/web fetch, test whether the PR is public, or scrape HTML. Private repositories can return an unauthenticated `404`; this does not prove the PR URL is wrong.
- Never discover the PR using `git ls-remote` or guessed `refs/pull-requests/*`, or infer its source/destination from the default branch. The API response is authoritative.
- Git credential-manager access and a browser login do not authenticate REST requests. If REST credentials are missing, stop and explain the required variables; do not try anonymous access or Git discovery as a workaround.

## 2. Authenticate

Credentials come only from environment variables. Pick the first that is set:

On Windows, VS Code can retain a stale process environment after variables are saved. Before reporting missing credentials, resolve only these three named variables from Process, then User, then Machine scope (first nonempty wins). Do not enumerate unrelated environment variables or print values. In every fresh PowerShell command that needs credentials, run this preflight in the same process as the request:

```powershell
foreach ($name in 'BITBUCKET_EMAIL', 'BITBUCKET_API_TOKEN', 'BITBUCKET_ACCESS_TOKEN') {
    foreach ($scope in 'Process', 'User', 'Machine') {
        $value = [Environment]::GetEnvironmentVariable($name, $scope)
        if (-not [string]::IsNullOrWhiteSpace($value)) {
            [Environment]::SetEnvironmentVariable($name, $value, 'Process')
            break
        }
    }
}
```

This changes only the request process, not saved settings. On Linux/CI use process variables only. If credentials are still absent, stop once with setup guidance; never probe alternative variable names or search files for tokens. Fully exit and reopen VS Code to refresh its inherited environment.

| Variables | Header |
| --- | --- |
| `BITBUCKET_EMAIL` + `BITBUCKET_API_TOKEN` (Atlassian API token, scopes `read:pullrequest:bitbucket`, `read:repository:bitbucket`; add `write:pullrequest:bitbucket` to post comments) | Basic: `-u "$EMAIL:$TOKEN"` |
| `BITBUCKET_ACCESS_TOKEN` (workspace/repository access token) | `-H "Authorization: Bearer $TOKEN"` |

Bitbucket app passwords are retired; do not suggest them. If no variable is set, or a call returns `401`/`403`, stop and tell the user which variables to set. Do not ask them to paste the token into chat.

On Windows, call `curl.exe` (not the PowerShell `curl` alias) and reference variables as `$env:BITBUCKET_API_TOKEN`. On Linux or CI, use `curl` with `"$BITBUCKET_API_TOKEN"` and parse JSON with `jq`. Always pass `-sS -f -L` and `--max-time 60`.

Use native PowerShell on Windows: `ConvertFrom-Json`, `Select-Object -First 80`, and `Select-String`, not `sed`, `head`, or `jq` unless explicitly available. For Basic auth, form the argument as `"$($env:BITBUCKET_EMAIL):$($env:BITBUCKET_API_TOKEN)"`; for Bearer auth use `"Authorization: Bearer $env:BITBUCKET_ACCESS_TOKEN"`. Do not print these arguments.

On an authenticated `404`, stop and report that the PR may not exist or the credential may lack access; ask the user to verify both. Do not retry the HTML page, alternate URL spellings, or guessed refs. On other failures, report HTTP status and a concise API error, not HTML bodies, raw headers, or secrets. Never forward credentials to a different host on a redirect (`--location-trusted` is forbidden).

## 3. Fetch

| Need | Request | Keep |
| --- | --- | --- |
| Metadata | `GET {base}` | `title`, `description`, `author.display_name`, `state`, `draft`, `source.branch.name`, `source.commit.hash`, `destination.branch.name`, `destination.commit.hash`, `links.html.href` |
| Changed files | `GET {base}/diffstat?pagelen=100` | `status`, `old.path`, `new.path`, `lines_added`, `lines_removed`; follow `next` until absent |
| Unified diff | `GET {base}/diff` (redirects; `-L` required) | full text |
| Existing comments | `GET {base}/comments?pagelen=100` | `id`, `inline.path`, `inline.to`, `content.raw`, `deleted`; skip deleted; follow `next` |

Pipe JSON through `ConvertFrom-Json` (PowerShell) or `jq`. Keep only the fields above in context.

## 4. Read full files locally

The diff alone hides surrounding code, so also use a local clone of the same repository (the workspace, or a path the user gives).

1. Verify it is the right repo: `git remote get-url origin` must contain `{workspace}/{repo}`.
2. `git fetch origin <source-branch> <destination-branch>`. If the source branch was deleted, fetch by commit hash.
3. Changed files: `git diff --name-status origin/<dst>...origin/<src>`. The three-dot form matches what the PR shows.
4. File content at the PR head: `git show origin/<src>:<path>`.
5. Whitespace defects: `git diff --check origin/<dst>...origin/<src>`.

Never `checkout`, `switch`, `reset`, `stash`, `commit`, or `push`, because the user's working tree must stay untouched. When a tool needs real files (Prettier, `dotnet format`), export only the changed files with `git show` into a temp folder under `$env:TEMP\pr-review-<id>\`. Mirror the repo paths, copy the relevant config files (`.prettierrc`, `.editorconfig`), and delete the folder afterwards.

If no local clone exists, fall back to the API diff plus `GET https://api.bitbucket.org/2.0/repositories/{workspace}/{repo}/src/{source-commit}/{path}` for full files.

## 5. Find the Jira key

Search, in order, the PR title, the source branch name, the description, and the commit messages (`git log --format=%s origin/<dst>..origin/<src>`) for `\b([A-Z][A-Z0-9]+)[-_](\d+)\b`. Normalize to `KEY-123`. Collect every distinct key. If none is found, say so and ask the user for it.

## 6. Post comments (only after explicit user approval)

`POST {base}/comments` with `Content-Type: application/json`:

```json
{ "content": { "raw": "Please add `.ConfigureAwait(false)` to this await.\n\n```csharp\nawait repo.SaveAsync(ct).ConfigureAwait(false);\n```\n\nReviewed with GitHub Copilot" } }
```

For an inline comment, add `"inline": { "path": "<new.path>", "to": <line in the new file> }`. Use `"from": <old line>` only for a removed line. The line must be inside a diff hunk, or Bitbucket attaches the comment to the file instead.

- Write the body to a temp JSON file and pass `--data-binary "@file.json"` so quoting survives PowerShell.
- Before every POST or PUT, keep the body author-facing: issue, impact when useful, and fix; no severity tags, rule IDs, agent headers, diagnostic output/counts, or detection commentary. Keep diagnostics in the chat/CI report. Append `Reviewed with GitHub Copilot` in its own paragraph to every comment, including summaries; any hidden head marker follows it.
- Before posting, compare each comment against the existing ones with the same `path` and `to`. Skip a near-duplicate.
- Post one comment per finding. Send the summary as one general (non-inline) comment.
- To replace an earlier comment of your own (for example the summary after a new push), `PUT {base}/comments/<id>` with the same body shape.
- Report each `POST` result (HTTP status and the comment `id`). Stop at the first `401`, `403`, or `429`.
