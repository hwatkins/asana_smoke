defmodule Mix.Tasks.Smoke.Live do
  use Mix.Task

  @shortdoc "Runs read-only live API checks against Asana"

  @moduledoc """
  Runs a read-only smoke pass against live Asana APIs using `ASANA_ACCESS_TOKEN`.

      ASANA_ACCESS_TOKEN=... mix smoke.live
  """

  @impl Mix.Task
  def run(_args) do
    Mix.Task.run("app.start")

    token = System.get_env("ASANA_ACCESS_TOKEN")

    if is_nil(token) or token == "" do
      Mix.raise("ASANA_ACCESS_TOKEN is required for mix smoke.live")
    end

    connection = Asana.Connection.new(token)

    {:ok, workspace_gid} = smoke_workspace_gid(connection)

    checks = [
      {"workspaces.get_workspace/3",
       fn ->
         Asana.Api.Workspaces.get_workspace(
           connection,
           to_string(workspace_gid),
           opt_fields: ["gid", "name"]
         )
       end},
      {"users.get_users_in_workspace/3",
       fn ->
         Asana.Api.Users.get_users_in_workspace(
           connection,
           to_string(workspace_gid),
           limit: 5,
           opt_fields: ["gid", "name"]
         )
       end},
      {"projects.get_projects_in_workspace/3",
       fn ->
         Asana.Api.Projects.get_projects_in_workspace(
           connection,
           to_string(workspace_gid),
           limit: 5,
           opt_fields: ["gid", "name"]
         )
       end},
      {"tags.query_all_tags_in_workspace/3",
       fn ->
         Asana.Api.Tags.query_all_tags_in_workspace(
           connection,
           workspace_gid,
           limit: 5,
           opt_fields: ["gid", "name"]
         )
       end},
      {"workspaces.get_typeahead/4",
       fn ->
         Asana.Api.Workspaces.get_typeahead(
           connection,
           to_string(workspace_gid),
           "user",
           query: "a",
           count: 5
         )
       end}
    ]

    failures =
      Enum.reduce(checks, [], fn {name, fun}, acc ->
        case fun.() do
          {:ok, _} ->
            Mix.shell().info("PASS #{name}")
            acc

          {:error, %Req.Response{status: status, body: body}} ->
            Mix.shell().error("FAIL #{name} -> HTTP #{status}: #{inspect(body)}")
            [name | acc]

          {:error, other} ->
            Mix.shell().error("FAIL #{name} -> #{inspect(other)}")
            [name | acc]
        end
      end)

    if failures == [] do
      Mix.shell().info("Live smoke checks passed.")
    else
      Mix.raise("live smoke failed for #{Enum.join(Enum.reverse(failures), ", ")}")
    end
  end

  defp smoke_workspace_gid(connection) do
    case Asana.Api.Workspaces.get_all_workspaces(
           connection,
           limit: 1,
           opt_fields: ["gid", "name"]
         ) do
      {:ok, %Asana.Model.WorkspaceArray{data: [workspace | _]}} ->
        with gid when not is_nil(gid) <- Map.get(workspace, :gid) || Map.get(workspace, :id),
             {parsed_gid, ""} <- Integer.parse(to_string(gid)) do
          {:ok, parsed_gid}
        else
          _ -> {:error, :workspace_gid_missing}
        end

      {:ok, %Asana.Model.WorkspaceArray{data: []}} ->
        {:error, :no_workspaces_available}

      {:error, reason} ->
        {:error, reason}
    end
  end
end
