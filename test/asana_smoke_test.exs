defmodule AsanaSmokeTest do
  use ExUnit.Case

  test "run/0 executes the API smoke suite without failures" do
    summary = AsanaSmoke.Smoke.run()

    assert summary.total >= 100
    assert summary.failures == []
    assert summary.successes == summary.total
  end

  test "run/0 covers the api modules we expect to ship" do
    summary = AsanaSmoke.Smoke.run()
    modules = MapSet.new(summary.modules)

    expected_modules = [
      Asana.Api.Attachments,
      Asana.Api.BatchAPI,
      Asana.Api.CustomFieldSettings,
      Asana.Api.CustomFields,
      Asana.Api.Events,
      Asana.Api.Items,
      Asana.Api.OrganizationExports,
      Asana.Api.Portfolios,
      Asana.Api.ProjectMemberships,
      Asana.Api.ProjectStatuses,
      Asana.Api.Projects,
      Asana.Api.Sections,
      Asana.Api.Stories,
      Asana.Api.Tags,
      Asana.Api.Tasks,
      Asana.Api.Team,
      Asana.Api.Typeahead,
      Asana.Api.UserTaskLists,
      Asana.Api.Users,
      Asana.Api.Webhooks,
      Asana.Api.Workspaces
    ]

    for module <- expected_modules do
      assert MapSet.member?(modules, module), "missing smoke coverage for #{inspect(module)}"
    end
  end
end
