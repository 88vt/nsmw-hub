---
name: unslop-code
description: >-
  Audits and refactors code to remove AI code slop: duplicated helpers, dead
  toggles/variables, init-order bugs, nil-optimistic guards, global leaks,
  unthrottled hot loops, and over-engineered abstractions. Use when the user
  asks to clean up, unslop, audit, simplify, or review a script or module for
  code quality.
---

# Unslop Code

Keep code small, direct, and honest. Deletion beats addition; boring beats clever.

## Slop Checklist

Scan target files for these concrete defects before editing:

1. **Fail-open nil handling**: Treating `nil` (especially from async caches or remote lookups) as "safe to proceed" instead of skipping. Always fail closed on destructive actions (sell, discard, delete, overwrite).
2. **Init-order & state-clobber bugs**: UI widgets or loops reading config fields before defaults are initialized, or reusing a boolean toggle key as a stats table (`S.foo = S.foo or {}`).
3. **Duplicated helpers & literals**: Same lookup, filter, or constant list written multiple times in one file. Hoist to one local constant/helper when used 3+ times.
4. **Dead code & fake controls**: Toggles, settings, variables, or functions that are assigned/rendered but never read in actual logic; shadowed locals (`local isX = isX(...)`).
5. **Global leaks & ordering traps**: Bare `function name()` instead of `local function name()`, or referencing a function in a connection before it is defined.
6. **Hot-loop waste & leaks**: Per-frame (`Heartbeat`/`RenderStepped`) callbacks doing repeated lookups or string builds without throttling, and tables/blacklists holding destroyed object references forever.
7. **YAGNI bloat & copy drift**: Single-use wrappers, speculative config for fixed values, comments that restate obvious code, and mixed languages in user-facing UI labels.

## Workflow

1. **Audit first**: List findings by severity (`Critical bugs` -> `Medium bugs` -> `Dead code / duplication`) with exact `file:line` references.
2. **Minimal diff**:
   - Fix real bugs first; never mix speculative refactors into a bugfix.
   - Delete dead code rather than commenting it out.
   - In Luau, watch the 200-register per-function cap: keep large UI builders split into small helper functions rather than piling locals into one block.
   - Preserve public APIs, saved state keys, and intentional calibration/safety knobs.
3. **Verify**:
   - Compile/run the modified script or test suite (for Roblox hubs, load via `real` MCP `live-reload` and verify live state + zero console errors).
   - Inspect `git diff --stat` to confirm the diff stayed tight and focused.
