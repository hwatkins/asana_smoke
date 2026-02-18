defmodule AsanaSmoke.Smoke do
  @moduledoc """
  Exercises the generated Asana API client by calling endpoint functions with
  a fake adapter response.
  """

  @type smoke_case :: %{
          module: module(),
          function: atom(),
          arity: non_neg_integer()
        }

  @type smoke_failure :: %{
          module: module(),
          function: atom(),
          arity: non_neg_integer(),
          reason: term()
        }

  @type smoke_summary :: %{
          total: non_neg_integer(),
          successes: non_neg_integer(),
          failures: [smoke_failure()],
          modules: [module()]
        }

  @doc """
  Runs the smoke suite across all exported `Asana.Api.*` endpoint functions.
  """
  @spec run() :: smoke_summary()
  def run do
    cases = smoke_cases()
    connection = smoke_connection()

    {successes, failures} =
      Enum.reduce(cases, {0, []}, fn smoke_case, {ok_count, failure_acc} ->
        case run_case(smoke_case, connection) do
          :ok ->
            {ok_count + 1, failure_acc}

          {:error, reason} ->
            failure = Map.put(smoke_case, :reason, reason)
            {ok_count, [failure | failure_acc]}
        end
      end)

    %{
      total: length(cases),
      successes: successes,
      failures: Enum.reverse(failures),
      modules: cases |> Enum.map(& &1.module) |> Enum.uniq()
    }
  end

  @spec smoke_connection() :: Asana.Connection.t()
  defp smoke_connection do
    adapter = fn request ->
      response =
        Req.Response.new(
          status: 400,
          body: %{
            "errors" => [],
            "method" => request.method |> to_string() |> String.upcase(),
            "request_url" => URI.to_string(request.url)
          }
        )

      {request, response}
    end

    Asana.Connection.new("smoke-token")
    |> Req.merge(adapter: adapter)
  end

  @spec smoke_cases() :: [smoke_case()]
  defp smoke_cases do
    api_modules()
    |> Enum.flat_map(&module_cases/1)
    |> Enum.sort_by(fn smoke_case ->
      {smoke_case.module, smoke_case.function, smoke_case.arity}
    end)
  end

  @spec api_modules() :: [module()]
  defp api_modules do
    {:ok, modules} = :application.get_key(:asana, :modules)

    Enum.filter(modules, fn module ->
      module
      |> Atom.to_string()
      |> String.starts_with?("Elixir.Asana.Api.")
    end)
  end

  @spec module_cases(module()) :: [smoke_case()]
  defp module_cases(module) do
    module
    |> module_exports()
    |> Enum.group_by(fn {function, _arity} -> function end, fn {_function, arity} -> arity end)
    |> Enum.map(fn {function, arities} ->
      %{
        module: module,
        function: function,
        arity: Enum.min(arities)
      }
    end)
  end

  @spec module_exports(module()) :: [{atom(), non_neg_integer()}]
  defp module_exports(module) do
    module.module_info(:exports)
    |> Enum.reject(fn {function, _arity} ->
      function in [:module_info, :__info__]
    end)
  end

  @spec run_case(smoke_case(), Asana.Connection.t()) :: :ok | {:error, term()}
  defp run_case(%{module: module, function: function, arity: arity}, connection) do
    args = [connection | List.duplicate("123", arity - 1)]

    try do
      case apply(module, function, args) do
        {:ok, _value} ->
          :ok

        other ->
          {:error, {:unexpected_result, other}}
      end
    rescue
      exception ->
        {:error, Exception.message(exception)}
    catch
      kind, reason ->
        {:error, {kind, reason}}
    end
  end
end
