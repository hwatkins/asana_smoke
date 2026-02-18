defmodule AsanaSmoke do
  @moduledoc """
  Entrypoints for running smoke checks against the Asana client.
  """

  @doc """
  Runs the full smoke suite.
  """
  @spec run() :: AsanaSmoke.Smoke.smoke_summary()
  defdelegate run(), to: AsanaSmoke.Smoke
end
