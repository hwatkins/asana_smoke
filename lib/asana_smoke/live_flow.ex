defmodule AsanaSmoke.LiveFlow do
  @moduledoc """
  Runs a destructive live smoke scenario against Asana and cleans up all created resources.
  """

  @type summary :: %{
          project_gid: String.t() | nil,
          section_gids: [String.t()],
          task_gids: [String.t()],
          cleanup: %{
            deleted_project: boolean(),
            deleted_task_gids: [String.t()],
            errors: [term()]
          }
        }

  @type run_result :: {:ok, summary()} | {:error, term(), summary()}

  @type run_opts :: [
          token: String.t(),
          workspace_gid: String.t(),
          team_gid: String.t() | nil,
          task_count: pos_integer(),
          project_name_prefix: String.t(),
          api: module(),
          io: (String.t() -> any())
        ]

  @default_task_count 3
  @default_project_prefix "ex-asana-smoke"

  @spec run(run_opts()) :: run_result()
  def run(opts \\ []) when is_list(opts) do
    io = Keyword.get(opts, :io, &IO.puts/1)

    case fetch_required(opts, :token, ["ASANA_DEVELOPER_TOKEN", "ASANA_TOKEN"]) do
      {:ok, token} ->
        case fetch_required(opts, :workspace_gid, ["ASANA_WORKSPACE_GID"]) do
          {:ok, workspace_gid} ->
            ctx = %{
              token: token,
              workspace_gid: workspace_gid,
              team_gid: fetch_optional(opts, :team_gid, "ASANA_TEAM_GID"),
              task_count: Keyword.get(opts, :task_count, @default_task_count),
              project_name_prefix:
                Keyword.get(opts, :project_name_prefix, @default_project_prefix),
              api: Keyword.get(opts, :api, __MODULE__.Api),
              io: io
            }

            execute(ctx)

          {:error, reason} ->
            {:error, reason, empty_summary()}
        end

      {:error, reason} ->
        {:error, reason, empty_summary()}
    end
  end

  defp execute(ctx) do
    state = %{
      project_gid: nil,
      section_gids: [],
      task_gids: [],
      cleanup: %{deleted_project: false, deleted_task_gids: [], errors: []}
    }

    {result, state} = run_scenario(ctx, state)
    state = cleanup(ctx, state)
    summary = to_summary(state)

    case result do
      :ok -> {:ok, summary}
      {:error, reason} -> {:error, reason, summary}
    end
  end

  defp run_scenario(ctx, state) do
    case create_project(ctx, state) do
      {:ok, project_gid, state} ->
        case create_sections(ctx, project_gid, state) do
          {:ok, section_gids, state} ->
            case create_tasks(ctx, project_gid, state) do
              {:ok, task_gids, state} ->
                case move_tasks(ctx, section_gids, task_gids) do
                  :ok ->
                    case verify_tasks(ctx, project_gid, task_gids) do
                      :ok -> {:ok, state}
                      {:error, reason} -> {{:error, reason}, state}
                    end

                  {:error, reason} ->
                    {{:error, reason}, state}
                end

              {:error, reason, state} ->
                {{:error, reason}, state}
            end

          {:error, reason, state} ->
            {{:error, reason}, state}
        end

      {:error, reason, state} ->
        {{:error, reason}, state}
    end
  end

  defp create_project(ctx, state) do
    project_name = "#{ctx.project_name_prefix}-#{System.system_time(:millisecond)}"
    ctx.io.("Creating project #{project_name}")

    case ctx.api.create_project(ctx.token, ctx.workspace_gid, ctx.team_gid, project_name) do
      {:ok, project} ->
        case extract_gid(project) do
          {:ok, project_gid} ->
            {:ok, project_gid, %{state | project_gid: project_gid}}

          {:error, reason} ->
            {:error, {:missing_project_gid, reason}, state}
        end

      {:error, reason} ->
        {:error, {:create_project_failed, reason}, state}
    end
  end

  defp create_sections(ctx, project_gid, state) do
    ctx.io.("Creating sections in project #{project_gid}")
    names = ["Smoke Backlog", "Smoke Done"]

    Enum.reduce_while(names, {:ok, [], state}, fn name, {:ok, section_gids, current_state} ->
      case ctx.api.create_section(ctx.token, project_gid, name) do
        {:ok, section} ->
          case extract_gid(section) do
            {:ok, section_gid} ->
              updated_gids = section_gids ++ [section_gid]
              updated_state = %{current_state | section_gids: updated_gids}
              {:cont, {:ok, updated_gids, updated_state}}

            {:error, reason} ->
              {:halt, {:error, {:missing_section_gid, reason}, current_state}}
          end

        {:error, reason} ->
          {:halt, {:error, {:create_section_failed, reason}, current_state}}
      end
    end)
  end

  defp create_tasks(ctx, project_gid, state) do
    ctx.io.("Creating #{ctx.task_count} tasks in project #{project_gid}")

    task_names =
      1..ctx.task_count
      |> Enum.map(&"Smoke Task #{&1}")

    Enum.reduce_while(task_names, {:ok, [], state}, fn task_name,
                                                       {:ok, task_gids, current_state} ->
      case ctx.api.create_task(ctx.token, ctx.workspace_gid, project_gid, task_name) do
        {:ok, task} ->
          case extract_gid(task) do
            {:ok, task_gid} ->
              updated_gids = task_gids ++ [task_gid]
              updated_state = %{current_state | task_gids: updated_gids}
              {:cont, {:ok, updated_gids, updated_state}}

            {:error, reason} ->
              {:halt, {:error, {:missing_task_gid, reason}, current_state}}
          end

        {:error, reason} ->
          {:halt, {:error, {:create_task_failed, reason}, current_state}}
      end
    end)
  end

  defp move_tasks(_ctx, [_from_section, _to_section], []), do: :ok

  defp move_tasks(ctx, [from_section, to_section], [head_task | tail_tasks]) do
    with :ok <- move_task_list(ctx, from_section, [head_task | tail_tasks]),
         :ok <- ctx.api.move_task_to_section(ctx.token, to_section, head_task),
         :ok <- maybe_complete_reopen_first_tail(ctx, tail_tasks) do
      :ok
    else
      {:error, reason} -> {:error, {:move_task_failed, reason}}
    end
  end

  defp move_tasks(_ctx, _sections, _tasks), do: {:error, :expected_two_sections}

  defp move_task_list(ctx, section_gid, task_gids) do
    Enum.reduce_while(task_gids, :ok, fn task_gid, :ok ->
      case ctx.api.move_task_to_section(ctx.token, section_gid, task_gid) do
        :ok -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp maybe_complete_reopen_first_tail(_ctx, []), do: :ok

  defp maybe_complete_reopen_first_tail(ctx, [task_gid | _]) do
    with :ok <- ctx.api.complete_task(ctx.token, task_gid),
         :ok <- ctx.api.reopen_task(ctx.token, task_gid) do
      :ok
    end
  end

  defp verify_tasks(ctx, project_gid, expected_task_gids) do
    case ctx.api.list_tasks(ctx.token, project_gid) do
      {:ok, tasks} when is_list(tasks) ->
        listed =
          tasks
          |> Enum.map(&extract_gid!/1)
          |> MapSet.new()

        expected = MapSet.new(expected_task_gids)

        if MapSet.subset?(expected, listed) do
          :ok
        else
          {:error, {:task_verification_failed, expected_task_gids, MapSet.to_list(listed)}}
        end

      {:error, reason} ->
        {:error, {:list_tasks_failed, reason}}
    end
  end

  defp cleanup(ctx, state) do
    {deleted_tasks, task_errors} =
      Enum.reduce(Enum.reverse(state.task_gids), {[], []}, fn task_gid, {deleted, errors} ->
        case ctx.api.delete_task(ctx.token, task_gid) do
          :ok -> {[task_gid | deleted], errors}
          {:error, reason} -> {deleted, [{:delete_task_failed, task_gid, reason} | errors]}
        end
      end)

    {deleted_project, project_errors} =
      case state.project_gid do
        nil ->
          {false, []}

        project_gid ->
          case ctx.api.delete_project(ctx.token, project_gid) do
            :ok -> {true, []}
            {:error, reason} -> {false, [{:delete_project_failed, project_gid, reason}]}
          end
      end

    cleanup = %{
      deleted_project: deleted_project,
      deleted_task_gids: Enum.reverse(deleted_tasks),
      errors: Enum.reverse(task_errors ++ project_errors)
    }

    %{state | cleanup: cleanup}
  end

  defp to_summary(state) do
    %{
      project_gid: state.project_gid,
      section_gids: state.section_gids,
      task_gids: state.task_gids,
      cleanup: state.cleanup
    }
  end

  defp empty_summary do
    %{
      project_gid: nil,
      section_gids: [],
      task_gids: [],
      cleanup: %{deleted_project: false, deleted_task_gids: [], errors: []}
    }
  end

  defp fetch_required(opts, key, env_keys) do
    value =
      Keyword.get(opts, key) ||
        Enum.find_value(env_keys, fn env_key -> System.get_env(env_key) end)

    if is_binary(value) and value != "" do
      {:ok, value}
    else
      {:error, {:missing_required_option, key, env_keys}}
    end
  end

  defp fetch_optional(opts, key, env_key) do
    case Keyword.get(opts, key) || System.get_env(env_key) do
      value when is_binary(value) and value != "" -> value
      _ -> nil
    end
  end

  defp extract_gid!(value) do
    case extract_gid(value) do
      {:ok, gid} -> gid
      {:error, reason} -> raise "missing gid in value: #{inspect(reason)}"
    end
  end

  defp extract_gid(%{gid: gid}) when is_binary(gid), do: {:ok, gid}
  defp extract_gid(%{"gid" => gid}) when is_binary(gid), do: {:ok, gid}
  defp extract_gid(value), do: {:error, value}

  defmodule Api do
    @moduledoc false

    def create_project(token, workspace_gid, team_gid, name) do
      if is_binary(team_gid) do
        case Asana.Generated.Projects.create_project_for_team(
               team_gid,
               %{data: %{name: name}},
               token: token,
               opt_fields: "gid,name"
             ) do
          {:ok, body} -> unwrap_data(body)
          {:error, reason} -> {:error, reason}
        end
      else
        case Asana.Projects.create_openapi(
               %{name: name, workspace: workspace_gid},
               token: token,
               opt_fields: ["gid", "name"]
             ) do
          {:ok, project} -> {:ok, project}
          {:error, reason} -> {:error, reason}
        end
      end
    end

    def create_section(token, project_gid, name) do
      case Asana.Generated.Sections.create_section_for_project(
             project_gid,
             %{data: %{name: name}},
             token: token,
             opt_fields: "gid,name"
           ) do
        {:ok, body} -> unwrap_data(body)
        {:error, reason} -> {:error, reason}
      end
    end

    def create_task(token, workspace_gid, project_gid, name) do
      case Asana.Tasks.create_openapi(
             %{name: name, workspace: workspace_gid, projects: [project_gid]},
             token: token,
             opt_fields: ["gid", "name", "completed"]
           ) do
        {:ok, task} -> {:ok, task}
        {:error, reason} -> {:error, reason}
      end
    end

    def move_task_to_section(token, section_gid, task_gid) do
      case Asana.Generated.Sections.add_task_for_section(
             section_gid,
             %{data: %{task: task_gid}},
             token: token
           ) do
        {:ok, _} -> :ok
        {:error, reason} -> {:error, reason}
      end
    end

    def complete_task(token, task_gid) do
      case Asana.Tasks.complete_openapi(task_gid, token: token, opt_fields: ["gid", "completed"]) do
        {:ok, _task} -> :ok
        {:error, reason} -> {:error, reason}
      end
    end

    def reopen_task(token, task_gid) do
      case Asana.Tasks.reopen_openapi(task_gid, token: token, opt_fields: ["gid", "completed"]) do
        {:ok, _task} -> :ok
        {:error, reason} -> {:error, reason}
      end
    end

    def list_tasks(token, project_gid) do
      tasks =
        Asana.Tasks.list_openapi(project_gid,
          token: token,
          opt_fields: ["gid", "name", "completed"]
        )
        |> Enum.to_list()

      {:ok, tasks}
    end

    def delete_task(token, task_gid) do
      case Asana.Tasks.delete_openapi(task_gid, token: token) do
        {:ok, _} -> :ok
        {:error, reason} -> {:error, reason}
      end
    end

    def delete_project(token, project_gid) do
      case Asana.Projects.delete_openapi(project_gid, token: token) do
        {:ok, _} -> :ok
        {:error, reason} -> {:error, reason}
      end
    end

    defp unwrap_data(%{"data" => data}), do: {:ok, data}
    defp unwrap_data(%{data: data}), do: {:ok, data}
    defp unwrap_data(other), do: {:error, {:unexpected_response, other}}
  end
end
