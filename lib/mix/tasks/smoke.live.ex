defmodule Mix.Tasks.Smoke.Live do
  use Mix.Task

  @shortdoc "Runs destructive live lifecycle checks against Asana with cleanup"

  @moduledoc """
  Runs a destructive lifecycle smoke pass against live Asana APIs.

      ASANA_DEVELOPER_TOKEN=... ASANA_WORKSPACE_GID=... mix smoke.live

  You can also pass values as CLI options:

      mix smoke.live --token ... --workspace-gid ... [--team-gid ...] [--task-count 5]
  """

  @impl Mix.Task
  def run(args) do
    Mix.Task.run("app.start")

    opts = parse_args(args)

    Mix.shell().info("WARNING: smoke.live creates and deletes real Asana resources.")
    Mix.shell().info("WARNING: use a dedicated sandbox workspace/team, not production projects.")

    case AsanaSmoke.run_live(Keyword.put(opts, :io, &Mix.shell().info/1)) do
      {:ok, summary} ->
        Mix.shell().info("PASS live lifecycle smoke")
        Mix.shell().info("Created project: #{summary.project_gid}")
        Mix.shell().info("Created sections: #{Enum.join(summary.section_gids, ", ")}")
        Mix.shell().info("Created tasks: #{Enum.join(summary.task_gids, ", ")}")
        Mix.shell().info("Cleanup deleted project: #{summary.cleanup.deleted_project}")

        Mix.shell().info(
          "Cleanup deleted tasks: #{Enum.join(summary.cleanup.deleted_task_gids, ", ")}"
        )

        Mix.shell().info("Live smoke checks passed.")

      {:error, reason, summary} ->
        Mix.shell().error("FAIL live lifecycle smoke -> #{inspect(reason)}")
        Mix.shell().error("Created project: #{inspect(summary.project_gid)}")
        Mix.shell().error("Created sections: #{inspect(summary.section_gids)}")
        Mix.shell().error("Created tasks: #{inspect(summary.task_gids)}")
        Mix.shell().error("Cleanup: #{inspect(summary.cleanup)}")
        Mix.raise("live smoke failed")
    end
  end

  defp parse_args(args) do
    {opts, _rest, _invalid} =
      OptionParser.parse(args,
        strict: [
          token: :string,
          workspace_gid: :string,
          team_gid: :string,
          task_count: :integer,
          project_name_prefix: :string
        ]
      )

    opts
  end
end
