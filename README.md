# Asana Smoke

Consumer-side smoke test app for `ex_asana`.

This project pulls `ex_asana` from GitHub and executes a broad API surface
smoke suite without needing real Asana credentials.

## Dependency under test

`mix.exs` is configured to test the GitHub branch:

```elixir
{:asana, git: "https://github.com/hwatkins/ex_asana.git", branch: "main"}
```

## What it covers

- Discovers all `Asana.Api.*` modules from the dependency.
- Executes the minimum-arity form of each exported endpoint function.
- Uses a fake Req adapter to return a stable `400` API-style error payload.
- Verifies calls return `{:ok, ...}` decode results instead of crashing.

Current smoke scope: 125 endpoint function calls.

## Run

```bash
mix deps.get
mix test
mix smoke
```

`mix smoke` prints a pass/fail summary and raises on any failure.

## Run with a real token (read-only)

To exercise live Asana APIs before publishing to Hex:

```bash
ASANA_ACCESS_TOKEN=your_token_here mix smoke.live
```

`mix smoke.live` only runs read-only checks and will fail fast if
`ASANA_ACCESS_TOKEN` is missing.

Expected output (example):

```text
PASS workspaces.get_workspace/3
PASS users.get_users_in_workspace/3
PASS projects.get_projects_in_workspace/3
PASS tags.query_all_tags_in_workspace/3
PASS workspaces.get_typeahead/4
Live smoke checks passed.
```
