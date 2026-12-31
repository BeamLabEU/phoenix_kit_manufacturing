defmodule PhoenixKitManufacturing.MigrationsVersionTest do
  @moduledoc """
  How the chain reads its installed version, through core's
  `PhoenixKit.Migrations.ModuleChain`: a missing table, each marker form, and a
  table without a marker. These are the answers the module's own reader gave
  before it moved to core, so an installed site reads the same version.
  """
  use PhoenixKitManufacturing.DataCase, async: false

  alias PhoenixKitManufacturing.Migrations, as: Chain
  alias PhoenixKitManufacturing.Test.Repo, as: VersionRepo

  @prefix "pk_mc_version_test"
  @table "phoenix_kit_machines"

  setup do
    VersionRepo.query!("CREATE SCHEMA #{@prefix}")
    :ok
  end

  defp create_version_table(comment) do
    VersionRepo.query!("CREATE TABLE #{@prefix}.#{@table} (id integer)")

    if comment do
      VersionRepo.query!("COMMENT ON TABLE #{@prefix}.#{@table} IS '#{comment}'")
    end
  end

  test "a schema without the version table reads 0" do
    assert Chain.migrated_version_runtime(prefix: @prefix) == 0
    assert Chain.migrated_version_runtime(%{prefix: @prefix}) == 0
  end

  for {comment, expected} <- [
        {nil, 0},
        {"pkm_schema:1", 1},
        {"pkm_schema:0", 0},
        {"pkm_schema:-1", 0},
        {"pkm_schema:1 ", 0},
        {"1", 0},
        {"not a version", 0}
      ] do
    test "a version table commented #{inspect(comment)} reads #{expected}" do
      create_version_table(unquote(comment))
      assert Chain.migrated_version_runtime(prefix: @prefix) == unquote(expected)
    end
  end

  test "the test database's own install reads the current version" do
    assert Chain.migrated_version_runtime() == Chain.current_version()
  end

  defmodule BrokenRepo do
    def query(_sql, _params, _opts), do: {:error, %DBConnection.ConnectionError{message: "down"}}
  end

  # 0 means "not installed", and the update task answers it with a migration
  # that runs the chain from V1.
  test "an unreadable catalog raises instead of reading 0" do
    repo = Application.fetch_env!(:phoenix_kit, :repo)
    on_exit(fn -> Application.put_env(:phoenix_kit, :repo, repo) end)
    Application.put_env(:phoenix_kit, :repo, BrokenRepo)

    assert_raise PhoenixKit.Migrations.ModuleChain.UnreadableError, fn ->
      Chain.migrated_version_runtime()
    end
  end

  test "an invalid prefix raises instead of reading 0" do
    assert_raise ArgumentError, fn -> Chain.migrated_version_runtime(prefix: "bad prefix") end
  end
end
