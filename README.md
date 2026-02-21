# Asana Smoke

Consumer-side smoke app for `ex_asana`.

This project is wired to the local finished library in `../ex_asana` and
provides both:

- `mix smoke` for non-live deterministic flow checks
- `mix smoke.live` for destructive live lifecycle validation against Asana

## Dependency under test

`mix.exs` points at the local sibling repo:

```elixir
{:ex_asana, path: "../ex_asana"}
```

## WARNING (Production Safety)

`mix smoke.live` is **destructive**. It performs real write operations:

1. Creates a project
2. Creates sections in that project
3. Creates multiple tasks
4. Moves tasks between sections
5. Completes/reopens tasks
6. Deletes tasks and deletes the project

Use a dedicated sandbox workspace/team and test token. Do not run this against
production projects you care about.

Cleanup is always attempted, but no smoke script can guarantee cleanup if the
remote API is unavailable or permissions/rate limits block deletion.

## Required live inputs

- `ASANA_DEVELOPER_TOKEN` (or `ASANA_TOKEN`)
- `ASANA_WORKSPACE_GID`
- Optional: `ASANA_TEAM_GID` (recommended for organization workspaces)

You can pass values with env vars or CLI flags.

## Run

```bash
mix deps.get
mix test
mix smoke
```

## Live smoke (destructive)

Environment-variable form:

```bash
ASANA_DEVELOPER_TOKEN=your_token \
ASANA_WORKSPACE_GID=your_workspace_gid \
ASANA_TEAM_GID=optional_team_gid \
mix smoke.live
```

CLI-argument form:

```bash
mix smoke.live \
  --token your_token \
  --workspace-gid your_workspace_gid \
  --team-gid optional_team_gid \
  --task-count 5 \
  --project-name-prefix ex-asana-prod-smoke
```

If the scenario fails, the task prints the failure reason and the cleanup
summary (deleted task IDs, project deletion status, and cleanup errors).
