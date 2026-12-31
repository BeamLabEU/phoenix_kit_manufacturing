defmodule PhoenixKitManufacturing.Web.DashboardLiveTest do
  use PhoenixKitManufacturing.LiveCase

  alias PhoenixKitManufacturing.{Machines, Paths}

  test "the machine and type tiles link to their lists, the planned one does not", %{conn: conn} do
    {:ok, _} = Machines.create_machine(%{name: "CNC-01"})
    {:ok, _} = Machines.create_machine(%{name: "CNC-02"})

    conn = put_test_scope(conn, fake_scope())
    {:ok, view, _html} = live(conn, "/en/admin/manufacturing")

    assert has_element?(view, ~s(.grid a[href="#{Paths.machines()}"]), "Machines")
    assert has_element?(view, ~s(.grid a[href="#{Paths.machines()}"] .tabular-nums), "2")
    assert has_element?(view, ~s(.grid a[href="#{Paths.types()}"]), "Machine Types")
    assert has_element?(view, ".grid", "Production Orders")
    refute has_element?(view, ".grid a", "Production Orders")
  end
end
