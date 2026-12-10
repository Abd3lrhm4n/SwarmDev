---
name: pr-review-rules
description: "House review rules for pull requests: whitespace and formatting noise, Prettier formatting of Angular files, translation-script key/value naming, missing .ConfigureAwait(false) in C#, forbidden project dependencies, unit tests for public methods in modern .NET projects, and naming quality. Use when reviewing a PR or diff for these team conventions, together with the stack best-practice skills."
user-invocable: false
disable-model-invocation: false
---

# PR Review Rules

Check each rule against **changed lines only**, plus the minimum surrounding code needed to judge them. Pre-existing problems on untouched lines are out of scope unless the PR makes them worse. Before applying the rules, read any project profile configured for the repository. It defines paths, the dependency matrix, and tooling. If no profile matches, apply the generic rule and say which project-specific checks were skipped.

Every finding needs `path:line` (the line in the new file), the rule ID, a severity, what is wrong, and a concrete fix.

Severities: **blocker** (breaks build/runtime, data, or a hard rule), **major** (convention violation that must be fixed before merge), **minor** (should fix), **nit** (optional polish).

## R1 Whitespace and formatting noise (all files)

Run `git diff --check <dst>...<src>`, and flag in added lines:
- Two or more consecutive blank lines, a blank line right after `{` or right before `}`, or blank lines at the start or end of a file.
- Trailing whitespace, tabs mixed with spaces, or indentation that differs from the surrounding code or `.editorconfig`.
- Mixed line endings within one file (CRLF lines in an LF file or the reverse), or a removed or added final newline that the rest of the repo does not use.
- Whitespace-only or reformat-only hunks in code the PR does not otherwise touch (noise that hides the real change). Severity **minor**.
- Commented-out code, leftover `console.log`, `debugger`, `Debug.WriteLine`, or `TODO` without a ticket key.
- For C#, if the .NET SDK is available, run `dotnet format whitespace <export-dir> --folder --verify-no-changes --include <files>` on the exported changed files and report its diagnostics.

## R2 Angular / front-end formatting (Prettier)

For changed `*.ts`, `*.html`, `*.scss`, `*.css`, and `*.json` files under the front-end root:
1. Use the project's `.prettierrc`. Do not invent options.
2. Export the changed files (see `bitbucket-pr`) and run `npx --yes prettier@3 --config <front-end>/.prettierrc --check <files>`. For each failing file, run `npx --yes prettier@3 --config <rc> <file>` and diff the result against the original so you can quote the exact lines.
3. If `npx` or the network is unavailable, review by hand against the `.prettierrc` options (print width, quotes, semicolons, trailing commas, indentation, `bracketSameLine`) and label the finding "manual check".

A Prettier mismatch is **major**. Fix: run Prettier on the file.

## R3 Translation scripts: key matches value

Applies to inserted or updated translation rows (location and table are in the project profile). For each `(key, value)` pair in the **English** script:
- Split the PascalCase or camelCase key into words and compare them with the value's words (case-insensitive, ignoring punctuation and the articles `a`, `an`, `the`).
- If the value has **6 words or fewer**, the key must be exactly those words in PascalCase, singular and plural included. `Purpose` → `Purpose` passes. `Purpose` → `Purposes` fails, and so does `Purposes` → `Purpose`. `NewPurpose` → `New Purpose` and `ProviderMustBeActive` → `The provider must be active` pass. `Save` → `Save changes` fails (use `SaveChanges`).
- If the value is longer, the key must be a faithful short summary that uses the value's main nouns and verbs, with no unrelated or misleading words. `CannotUseSameProviderAndAccount` → `Cannot use the same provider and account, please select a different provider or account` passes. `Error1` or `Msg` fails.
- System-generated keys (patterns listed in the profile) are exempt.
- Also check: every key added for one culture is added for every culture script in the same release. The `IF NOT EXISTS` key equals the inserted key, the culture literal matches the file's culture, every statement is followed by the batch separator, the key is not already defined in an earlier release, and no key is duplicated.

A key/value mismatch is **major**. Missing culture or separator is a **blocker**.

## R4 Missing `.ConfigureAwait(false)` (C#)

In production (non-test) C# files, every awaited `Task`, `Task<T>`, `ValueTask`, or `ValueTask<T>` on an added or modified line must end in `.ConfigureAwait(false)`. Read the whole statement, because a call can wrap across lines. Also check `await foreach (... in source.ConfigureAwait(false))` and `await using` (`.ConfigureAwait(false)` on the disposable).

Do **not** flag:
- Test projects. xUnit analyzer xUnit1030 forbids it there.
- `await Task.Yield()` and custom awaitables that have no `ConfigureAwait`.
- Code that needs the captured context after the await: ASP.NET (.NET Framework) controller, page, or filter code that uses `HttpContext.Current` or `Session`, and WinForms/WPF UI code. Flag the opposite instead: `ConfigureAwait(false)` followed by `HttpContext.Current` is a **blocker**.
- Places where the project profile explicitly lists an exemption.

A missing call is **major**. Report one finding per statement and quote it with the fix.

## R5 Project dependencies

For every `.csproj` in the diff, list the **added** `<ProjectReference>` items (and `<PackageReference>` items that pull in a sibling project's package). Check each one against the dependency matrix in the project profile. Also flag new references that:
- create a cycle,
- point from production code to a test project,
- point from a modern .NET project to a .NET Framework one,
- point from a lower layer up to a higher layer (a host or API project is the highest layer).

A forbidden reference is a **blocker**. Name the rule from the matrix and propose where the code should live instead (move the type to a shared or lower layer, or invert the dependency behind an interface).

## R6 Unit tests for public methods (modern .NET only)

Scope: projects whose `TargetFramework(s)` is `netX.Y`, `netstandard*`, or `netcoreapp*`. **Ignore .NET Framework projects** (`v4.x`, `net4x`), test projects, and generated code (EF migrations, `*.Designer.cs`, `*.g.cs`).

For every public method in a public type that the PR **adds or changes the body of**:
1. Find the test project by the profile's convention (default `<Project>.Tests`).
2. Search it for a test that calls the method (`git grep -n "\.<MethodName>(" origin/<src> -- <test project>`) and that the PR adds or updates when the method's behavior changed.
3. If there is no test, report a **major** finding and name the scenarios a test should cover (happy path, each validation or guard branch, error path).

Exempt: interface members without a body, abstract members, properties, constructors, records or DTOs without logic, `Program`/`Startup`, DI registration extension methods, and controller actions that only forward one call (flag these **minor** if the forwarded service is also untested). If no test project exists for the changed project, report it once, as a **major** finding.

## R7 Naming quality

For new or renamed variables, parameters, methods, classes, files, and translation keys:
- Names reveal intent, use domain vocabulary from the ticket, and are pronounceable. Flag `data`, `obj`, `temp`, `res`, `item2`, `flag`, `helper`, `manager`, `x` (outside short lambdas), and unexplained abbreviations.
- Methods start with a verb that matches the behavior (`Get` does not mutate; `Is`/`Has`/`Can` return `bool`). `Async` suffix is used in C# if and only if the method returns an awaitable.
- Classes and records are nouns. Interfaces start with `I`. Collections are plural, and booleans read as a predicate (`isActive`, `hasAccess`).
- Language casing: C# PascalCase members, `_camelCase` private fields, camelCase locals. TypeScript camelCase members, PascalCase types, `$` suffix for observables. NgRx actions follow `[Source] Event`.
- The name matches what the code does after the change. A stale name after a behavior change is **major**; everything else is **minor** or **nit**.
- Spelling mistakes in identifiers are **minor**. Always propose the better name.
