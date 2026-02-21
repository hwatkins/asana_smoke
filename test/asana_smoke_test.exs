defmodule AsanaSmokeTest do
  use ExUnit.Case

  test "run/0 executes fake smoke suite without failures" do
    summary = AsanaSmoke.Smoke.run()

    assert summary.total == 1
    assert summary.failures == []
    assert summary.successes == summary.total
    assert summary.details.project_gid == "project-1"
    assert length(summary.details.section_gids) == 2
    assert length(summary.details.task_gids) == 3
    assert summary.details.cleanup.deleted_project
  end

  test "run_live/1 returns missing option errors when token/workspace are absent" do
    assert {:error, {:missing_required_option, :token, _}, _} =
             AsanaSmoke.run_live(
               token: "",
               workspace_gid: "workspace-1",
               api: AsanaSmoke.Smoke.FakeApi,
               io: fn _ -> :ok end
             )

    assert {:error, {:missing_required_option, :workspace_gid, _}, _} =
             AsanaSmoke.run_live(
               token: "token",
               workspace_gid: "",
               api: AsanaSmoke.Smoke.FakeApi,
               io: fn _ -> :ok end
             )
  end

  test "run_live/1 attempts cleanup when lifecycle step fails" do
    api = __MODULE__.FailingApi

    assert {:error, {:move_task_failed, :forced_failure}, summary} =
             AsanaSmoke.run_live(
               token: "token",
               workspace_gid: "workspace-1",
               task_count: 1,
               api: api,
               io: fn _ -> :ok end
             )

    assert summary.project_gid == "project-1"
    assert summary.task_gids == ["task-1"]
    assert summary.cleanup.deleted_project
    assert summary.cleanup.deleted_task_gids == ["task-1"]
    assert summary.cleanup.errors == []
  end

  defmodule FailingApi do
    def create_project(_token, _workspace_gid, _team_gid, _name),
      do: {:ok, %{"gid" => "project-1"}}

    def create_section(_token, _project_gid, "Smoke Backlog"), do: {:ok, %{"gid" => "section-1"}}
    def create_section(_token, _project_gid, "Smoke Done"), do: {:ok, %{"gid" => "section-2"}}
    def create_task(_token, _workspace_gid, _project_gid, _name), do: {:ok, %{"gid" => "task-1"}}
    def move_task_to_section(_token, _section_gid, _task_gid), do: {:error, :forced_failure}
    def complete_task(_token, _task_gid), do: :ok
    def reopen_task(_token, _task_gid), do: :ok
    def list_tasks(_token, _project_gid), do: {:ok, []}
    def delete_task(_token, _task_gid), do: :ok
    def delete_project(_token, _project_gid), do: :ok
  end
end
