---
name: confluence-api-doc
description: Generate Confluence-ready markdown documentation for a single API/transaction endpoint, following a fixed internal template (Table of Contents, POST/GET Request, Parameters, Sample Request, Validations, Implementation, Sample Response). Use this skill whenever the user asks to "document this endpoint", "write a Confluence page for this API", "make a TRN/transaction doc", pastes a C# controller action or validator and wants it turned into endpoint documentation, or references operation IDs like "TRN27", "TRN28" etc. Trigger this even if the user only pastes code and says something brief like "doc this" or "write the confluence page for this" — that phrasing alone is enough. Always output as markdown text in the chat, never as a file.
---

# Confluence API Endpoint Doc

Generates a single Confluence page (as inline markdown, not a file) documenting one API/transaction endpoint, matching a fixed internal template used for "TRN" (transaction) style operations.

## When this applies

Use this skill for documenting one HTTP endpoint at a time: its route, parameters, request shape, validation rules, what it does internally, and its sample responses. This is NOT a general Confluence page template — it's specific to endpoint/operation documentation.

If the user pastes C# controller/action code, a request model, or a FluentValidation-style validator class, read it carefully and extract real info (route, param types, required/optional, validation rules) rather than inventing details. If the user only describes the endpoint in prose, work from what they say and ask for anything critical that's missing (see "Required info" below).

## Output format rules

- Always output as **markdown directly in the chat response** — never create a `.md` file, never call `create_file` for this. The user copies/pastes it into Confluence themselves.
- Match the structure and heading order exactly as shown in the template below.
- Use a numbered Table of Contents at the top with markdown anchor links to each section.
- Use fenced code blocks (` ```http ` for the request line, ` ```json ` for request/response bodies) so syntax highlighting carries over reasonably when pasted into Confluence's markdown import/editor.

## Required info to produce a doc

Before writing, make sure you have (ask only for what's missing — don't ask about things already given or inferable from pasted code):

1. **Operation ID** — e.g. `TRN27`. Per the user's convention, this comes from `[SwaggerOperation(OperationId = "TRN27")]` in the code, or the user gives it directly. If genuinely not provided and not in code, ask for it — don't invent a number.
2. **Action name** — PascalCase method/feature name, e.g. `UpdatePrimaryNumber`. Comes from the controller action method name, or the user's description.
3. **HTTP method + route** — e.g. `POST /v0/Transaction/updatePrimaryNumber`.
4. **Parameters** — name, C#/.NET data type (`int`, `string`, `bool`, `DateTime`, `decimal`, `Guid`, etc.), whether required/optional, and any comments.

Validations and Implementation are optional sections — include them only if the user provides that information (validation rules, or a description of backend behavior/which table or service gets updated). Don't fabricate validation logic or implementation details that weren't given.

## Template structure

Produce the page in exactly this order:

```markdown
# {OperationId} {ActionName}

## Table of Contents
1. [{METHOD} Request](#{method}-request)
2. [Parameters](#parameters)
3. [Sample Request](#sample-request)
4. [Validations](#validations)        <!-- omit from ToC if section omitted -->
5. [Implementation](#implementation)  <!-- omit from ToC if section omitted -->
6. [Sample Response](#sample-response)
   - [200/201](#200201)
   - [400](#400)

## {METHOD} Request

\`\`\`http
{METHOD} /v0/{Controller}/{action}
\`\`\`

## Parameters

| Key | DataType | Metadata | Comments |
|---|---|---|---|
| {ParamName} | {int/string/bool/...} | Required/Optional | {comment or blank} |

## Sample Request

\`\`\`json
{METHOD} /v0/{Controller}/{action}
{
  "ParamName": exampleValue,
  ...
}
\`\`\`

## Validations
- {ParamName}: {rule, e.g. "Must be a positive integer and required."}
- ...

## Implementation
{One or two sentences describing backend effect, e.g. "Update the PrimaryNumber in dbo.Services table."}

## Sample Response

\`\`\`json
200/201
{
  "message": "",
  "requestId": "string"
}
\`\`\`

\`\`\`json
400
{
  "message": "Error message describing the failure",
  "requestId": "string"
}
\`\`\`

\`\`\`json
404
{
  "message": "Error message describing the failure",
  "requestId": "string"
}
\`\`\`

\`\`\`json
500
{
  "message": "Error message describing the failure",
  "requestId": "string"
}
\`\`\`
```

## Notes on filling the template

- **Title**: always `{OperationId} {ActionName}` with a single space, e.g. `TRN27 UpdatePrimaryNumber` — no colons, no dashes.
- **Request line**: method in uppercase, route lowercase-after-controller-segment matching the original screenshot's style (`/v0/Transaction/updatePrimaryNumber` — controller segment PascalCase, action segment camelCase). If the user's code/route differs, mirror what they gave exactly rather than forcing this casing.
- **Parameters table**: one row per parameter. DataType uses C#/.NET conventions (`int`, `string`, `bool`, `DateTime`, `decimal`, `Guid`, `long`, etc.) unless the user's code shows otherwise. Metadata column is just `Required` or `Optional`. Leave Comments blank (empty cell) if nothing relevant to note — don't pad with filler text.
- **Sample Request**: realistic-looking example values consistent with the declared types (e.g. an `int` gets a plausible numeric ID, a `string` phone-like field gets a placeholder like `"555-1234"`). Don't reuse the literal example values from this skill's own template — generate ones appropriate to the actual endpoint.
- **Validations**: only from explicit rules given (either described by the user or read from a validator class). One bullet per field/rule. Common phrasing pattern: "{Field}: Must be {constraint} and required." or "{Field}: Must not be empty or null & {constraint}."
- **Implementation**: only if the user describes or the code shows what happens server-side (e.g. which table/service/repository method is touched). Keep it to 1-2 sentences, factual, no speculation.
- **Sample Response codes**: default to including 200/201, 400, 404, and 500 blocks unless the user says otherwise (e.g. "just show success and 400" or "this endpoint can't 404"). If the user gives an actual response shape (e.g. specific success payload fields beyond `message`/`requestId`), use those exact fields instead of the generic `message`/`requestId` shape.
- If the endpoint is a GET (or other method) rather than POST, adjust the "{METHOD} Request" heading and ToC entry accordingly (e.g. "GET Request"), and drop the Sample Request body if a GET has no body — query/path params still go in the Parameters table.

## Example interaction

If the user pastes a controller action like:

```csharp
[SwaggerOperation(OperationId = "TRN31")]
[HttpPost("v0/Transaction/cancelSubscription")]
public async Task<IActionResult> CancelSubscription([FromBody] CancelSubscriptionRequest request)
```

along with a request model and validator, extract: OperationId = `TRN31`, ActionName = `CancelSubscription`, route = `POST /v0/Transaction/cancelSubscription`, parameters from the request model's properties, validations from the validator's rules. Ask only about Implementation if it's not evident from the code (e.g. ask "what does this update/do on the backend?" if no service call is shown).

Then output the full markdown doc directly in the chat per the template above — no preamble walking through your extraction process, just the doc (a brief one-line intro like "Here's the Confluence doc for TRN31:" is fine).