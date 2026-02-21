defmodule AsanaSmoke do
  @moduledoc """
  Entrypoints for running smoke checks against the Asana client.
  """

  @doc """
  Runs the full smoke suite.
  """
  @spec run() :: AsanaSmoke.Smoke.smoke_summary()
  defdelegate run(), to: AsanaSmoke.Smoke

  @doc """
  Runs the destructive live flow and returns outcome + cleanup summary.
  """
  @spec run_live(keyword()) :: AsanaSmoke.LiveFlow.run_result()
  defdelegate run_live(opts \\ []), to: AsanaSmoke.LiveFlow, as: :run
end
