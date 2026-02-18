defmodule Mix.Tasks.Smoke do
  use Mix.Task

  @shortdoc "Runs Asana library smoke coverage checks"

  @moduledoc """
  Runs the Asana smoke suite and prints a summary.

      mix smoke
  """

  @impl Mix.Task
  def run(_args) do
    Mix.Task.run("app.start")

    summary = AsanaSmoke.run()

    Mix.shell().info("Smoke cases: #{summary.successes}/#{summary.total} passed")

    if summary.failures == [] do
      Mix.shell().info("All smoke checks passed.")
    else
      Mix.shell().error("Smoke check failures:")

      Enum.each(summary.failures, fn failure ->
        Mix.shell().error(
          "  #{inspect(failure.module)}.#{failure.function}/#{failure.arity} -> #{inspect(failure.reason)}"
        )
      end)

      Mix.raise("smoke suite failed")
    end
  end
end
