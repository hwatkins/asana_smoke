defmodule AsanaSmoke.Smoke do
  @moduledoc """
  Runs a non-live smoke scenario by executing the live flow against a fake API.
  """

  @type smoke_summary :: %{
          total: non_neg_integer(),
          successes: non_neg_integer(),
          failures: [term()],
          details: AsanaSmoke.LiveFlow.summary() | nil
        }

  @doc """
  Runs the smoke suite against a fake API implementation.
  """
  @spec run() :: smoke_summary()
  def run do
    case AsanaSmoke.LiveFlow.run(
           token: "smoke-token",
           workspace_gid: "workspace-1",
           task_count: 3,
           project_name_prefix: "smoke",
           api: __MODULE__.FakeApi,
           io: fn _ -> :ok end
         ) do
      {:ok, summary} ->
        %{total: 1, successes: 1, failures: [], details: summary}

      {:error, reason, summary} ->
        %{total: 1, successes: 0, failures: [reason], details: summary}
    end
  end

  defmodule FakeApi do
    @moduledoc false

    def create_project(_token, _workspace_gid, _team_gid, name) do
      {:ok, %{"gid" => "project-1", "name" => name}}
    end

    def create_section(_token, _project_gid, "Smoke Backlog"), do: {:ok, %{"gid" => "section-1"}}
    def create_section(_token, _project_gid, "Smoke Done"), do: {:ok, %{"gid" => "section-2"}}

    def create_task(_token, _workspace_gid, _project_gid, task_name) do
      id = task_name |> String.downcase() |> String.replace(" ", "-")
      {:ok, %{"gid" => id, "name" => task_name}}
    end

    def move_task_to_section(_token, _section_gid, _task_gid), do: :ok
    def complete_task(_token, _task_gid), do: :ok
    def reopen_task(_token, _task_gid), do: :ok

    def list_tasks(_token, _project_gid) do
      {:ok,
       [
         %{"gid" => "smoke-task-1"},
         %{"gid" => "smoke-task-2"},
         %{"gid" => "smoke-task-3"}
       ]}
    end

    def delete_task(_token, _task_gid), do: :ok
    def delete_project(_token, _project_gid), do: :ok
  end
end
