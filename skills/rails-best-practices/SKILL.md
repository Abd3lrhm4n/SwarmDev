---
name: rails-best-practices
description: "Write and review idiomatic Ruby on Rails code: skinny controllers, fat-model alternatives, ActiveRecord query and callback discipline, strong parameters, migrations, service objects, background jobs, caching, security (mass assignment, SQL injection, authorization), and RSpec/Minitest conventions. Use for any Rails or Ruby implementation or review task."
user-invocable: false
disable-model-invocation: false
---

# Ruby on Rails Best Practices

Guidance for implementing and reviewing Rails applications. Follow Rails conventions over configuration; deviate only where the project already does and note it. Check `Gemfile`, `config/application.rb`, and `.rubocop.yml` before assuming versions or style.

## Ruby Style

- Follow the project's RuboCop config; run it rather than guessing.
- `snake_case` methods/variables, `CamelCase` classes, `SCREAMING_SNAKE_CASE` constants; `?` for predicates, `!` for dangerous variants.
- Prefer `map`/`select`/`each_with_object`/`sum` over manual accumulation loops.
- Use guard clauses instead of nested conditionals; keep methods short and single-purpose.
- Use keyword arguments for anything with more than one parameter.
- Prefer `&.`, `fetch` with a default, and `presence`/`present?` over long nil checks.
- Freeze string constants; avoid mutating shared objects.

## Controllers

- Keep controllers thin: authenticate/authorize, parse params, call one collaborator, render/redirect.
- Stick to RESTful actions (`index`, `show`, `new`, `create`, `edit`, `update`, `destroy`); add a new controller rather than a custom action.
- **Always use strong parameters** — never `params.permit!` or pass raw `params` to a model.
- Load records scoped to the current user/tenant, not by bare id.
- No business logic, no direct SQL, no multi-step orchestration in a controller.

```ruby
class OrdersController < ApplicationController
  before_action :authenticate_user!

  def create
    order = Orders::Create.call(user: current_user, attributes: order_params)
    if order.persisted?
      redirect_to order, notice: "Order created."
    else
      render :new, status: :unprocessable_entity
    end
  end

  private

  def order_params
    params.require(:order).permit(:customer_id, :total_cents, line_items: [:sku, :quantity])
  end
end
```

## Models and ActiveRecord

- Models own validations, associations, and scopes — not HTTP concerns or view formatting.
- Extract cohesive behavior into concerns, POROs, form objects, query objects, or service objects before a model grows past a few hundred lines.
- Use scopes for reusable query fragments; return relations, never arrays, from scopes.
- Use `enum` for status columns instead of magic strings/integers.
- Keep callbacks minimal: acceptable for intra-model data normalization, **not** for sending email, calling APIs, or touching other aggregates — move those to a service or job.
- Add database-level constraints (`null: false`, unique indexes, foreign keys) to back model validations; uniqueness validation alone races.

## Query Discipline

- **Eliminate N+1** with `includes`/`preload`/`eager_load`; enable Bullet or strict loading in development.
- Select only needed columns (`select`, `pluck`) for large reads; use `find_each`/`in_batches` for bulk iteration.
- Push filtering/aggregation into the database instead of loading and filtering in Ruby.
- **Never interpolate user input into SQL.** Use placeholders: `where("name LIKE ?", "%#{q}%")` — and `sanitize_sql_like` for LIKE fragments.
- Index columns used in `where`, `order`, and foreign keys.
- Wrap multi-record writes in `transaction`; keep transactions short and free of external calls.
- Use `exists?` rather than `present?`/`any?` on a relation when you only need a boolean.

## Migrations

- Migrations must be reversible (`change`, or `up`/`down` when needed).
- Never edit a migration that has run in another environment — add a new one.
- Avoid data backfills inline with schema changes on large tables; use a separate task/job.
- Use `disable_ddl_transaction!` + `algorithm: :concurrently` for indexes on large Postgres tables.
- Keep `schema.rb`/`structure.sql` committed and in sync.

## Service Objects and Jobs

- A service object is a single-purpose class with one public entry point (`call`), returning a result rather than raising for expected failures.
- Use ActiveJob for anything slow or external (email, third-party APIs, file processing); enqueue **after** commit, and pass ids, not AR objects.
- Jobs must be idempotent and retry-safe.

## Views and Serialization

- No queries or business logic in views; use helpers, presenters, or view components.
- Escape by default — only use `html_safe`/`raw` on content you constructed and trust.
- Prefer partials with explicit locals; avoid deep implicit instance-variable coupling.
- For APIs, use an explicit serializer layer rather than `to_json` on models.

## Security

- Authorization on every action (Pundit/CanCanCan or explicit scoping) — authentication alone is not authorization.
- Never disable CSRF protection except on genuinely token-authenticated API endpoints.
- Keep secrets in credentials/ENV; never in source or logs. Filter sensitive params in `config/filter_parameter_logging.rb`.
- Validate and constrain file uploads and redirect targets (`redirect_to` with user-supplied URLs is an open-redirect risk).
- Keep dependencies patched; heed `bundle audit`/Dependabot findings.

## Caching and Performance

- Use fragment/Russian-doll caching with cache keys derived from `updated_at`/`cache_key_with_version`.
- Use `counter_cache` instead of repeated `COUNT` queries.
- Measure before optimizing; prefer query and index fixes over caching around a bad query.

## Testing

- Follow the project's framework (RSpec or Minitest) — do not mix.
- Model specs for validations/scopes/business rules, request specs for endpoint behavior, system specs sparingly for critical flows.
- Use factories with minimal attributes; avoid giant fixtures and `create` when `build`/`build_stubbed` suffices.
- Test behavior through public interfaces; stub external HTTP (WebMock/VCR), never real network calls.
- Assert on outcomes (status, persisted state, enqueued jobs), not on internal call sequences.

## Review Checklist

- [ ] Controllers thin, RESTful, using strong parameters and tenant/user-scoped lookups.
- [ ] Business logic in models/services, not controllers, views, or callbacks.
- [ ] No N+1 queries; large reads batched and column-limited.
- [ ] No string-interpolated SQL; user input always parameterized.
- [ ] DB constraints and indexes back validations and query patterns.
- [ ] Migrations reversible and additive; no edits to already-run migrations.
- [ ] Slow/external work in idempotent background jobs enqueued after commit.
- [ ] Every action authorized; secrets and sensitive params kept out of source and logs.
- [ ] Tests cover behavior via public interfaces with external calls stubbed.

## Output

Produce Rails code that follows the project's conventions and passes RuboCop, or report the specific anti-pattern found and its replacement (e.g. "`params.permit!` → explicit strong parameters", "callback sending email → background job", "`where(\"name = '#{input}'\")` → parameterized `where`", "fat controller action → service object").
