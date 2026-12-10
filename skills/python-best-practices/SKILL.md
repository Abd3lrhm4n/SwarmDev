---
name: python-best-practices
description: "Write and review idiomatic, modern Python (3.11+): typing, dataclasses, pathlib, comprehensions, context managers, error handling, logging, async/await, packaging, and pytest conventions. Use for any Python implementation or review task."
user-invocable: false
disable-model-invocation: false
---

# Python Best Practices

Guidance for writing idiomatic, maintainable Python on 3.11+. Apply when implementing or reviewing Python code. If the project pins an older interpreter or documents its own conventions, honor those and note the mismatch.

## Project Baseline

- Detect the toolchain before assuming: `pyproject.toml` is authoritative for dependencies, Python version, and tool config.
- Prefer the project's existing tools (`uv`, `poetry`, `pip-tools`, `ruff`, `black`, `mypy`, `pyright`) over introducing new ones.
- Never run or install into the system interpreter — use the project's virtual environment.
- Keep source under a package directory (`src/<package>/`) rather than loose top-level modules when the project already does so.

## Typing

Annotate all public functions, methods, and module-level constants.

```python
from collections.abc import Iterable, Sequence

def total(prices: Iterable[float], *, discount: float = 0.0) -> float:
    return sum(p * (1 - discount) for p in prices)
```

- Use built-in generics (`list[str]`, `dict[str, int]`) and `X | None` — not `List`, `Dict`, `Optional`.
- Import ABCs from `collections.abc`, not `typing`.
- Accept the widest reasonable type (`Sequence`, `Iterable`, `Mapping`); return the concrete one.
- Use `Protocol` for structural typing instead of inheritance-only interfaces.
- Use `TypeVar`/PEP 695 `def f[T](...)` syntax for generics when the project targets 3.12+.
- `typing.Final`, `Literal`, and `TypedDict` communicate intent better than bare `str`/`dict`.
- Reserve `Any` for genuine boundaries; prefer `object` plus narrowing.

## Data Modeling

- `@dataclass(frozen=True, slots=True)` for plain immutable data.
- `enum.Enum` / `StrEnum` instead of magic strings.
- Pydantic models only where validation/serialization at a boundary is actually needed.
- `NamedTuple` for lightweight positional records.

```python
from dataclasses import dataclass

@dataclass(frozen=True, slots=True)
class OrderSummary:
    id: int
    customer: str
    total: float
```

## Idioms

- Comprehensions and generator expressions over `map`/`filter` + `lambda`; use a loop when the logic no longer fits on one readable line.
- `pathlib.Path` instead of `os.path` string joining.
- `enumerate`, `zip`, `itertools` instead of manual index bookkeeping.
- f-strings for formatting; `%`-style only inside logging calls.
- Context managers (`with`) for every resource; write your own with `contextlib.contextmanager`.
- Structural pattern matching (`match`) for multi-shape dispatch, not as a plain `if/elif` replacement.
- Never use a mutable default argument — default to `None` and build inside.
- Prefer `functools.cached_property` / `lru_cache` over hand-rolled memo dicts.

## Errors and Logging

- Raise specific exceptions; define a small project-specific exception hierarchy rather than raising bare `Exception`.
- Never use a bare `except:`; catch the narrowest type and re-raise with `raise ... from err` to preserve the cause.
- Do not swallow exceptions silently — log with `logger.exception(...)` inside the handler.
- Use `logging.getLogger(__name__)`; never `print` for diagnostics in library or service code.
- Validate at system boundaries (I/O, HTTP, CLI input), not repeatedly in internal helpers.

## Async

- Use `async`/`await` for I/O-bound work; keep CPU-bound work in `asyncio.to_thread` or a process pool.
- Never block the event loop with `time.sleep`, synchronous HTTP, or synchronous DB drivers.
- Prefer `asyncio.TaskGroup` (3.11+) over loose `create_task` calls so failures propagate.
- Always use `async with` for async clients and sessions; reuse a client rather than creating one per call.

## Testing

- `pytest` with plain `assert`; parametrize instead of copy-pasting cases.
- Fixtures for setup; avoid module-level mutable state shared between tests.
- Mock at the boundary you own (`patch` the module where the name is looked up, not where it is defined).
- Test behavior and public API, not private helpers.

## Review Checklist

- [ ] Public functions and classes are fully type-annotated with modern syntax.
- [ ] No mutable default arguments, bare `except:`, or silently swallowed errors.
- [ ] `pathlib`, f-strings, comprehensions, and context managers used idiomatically.
- [ ] Data carriers are dataclasses/enums, not ad-hoc dicts and string constants.
- [ ] Logging via `logging`, not `print`; exceptions chained with `from`.
- [ ] Async code does not block the event loop.
- [ ] Tests are parametrized, isolated, and target public behavior.

## Output

Produce Python that passes the project's linter and type checker, or report the specific non-idiomatic pattern found and its replacement (e.g. "`Optional[str]` → `str | None`", "`os.path.join` → `pathlib.Path`", "mutable default `[]` → `None` sentinel").
