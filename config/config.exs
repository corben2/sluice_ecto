import Config

if config_env() == :test do
  # Points at a local Postgres. Set SLUICE_ECTO_SOCKET_DIR to use a Unix
  # socket directory instead of localhost, and PGPORT for another port.
  socket = System.get_env("SLUICE_ECTO_SOCKET_DIR")

  config :sluice_ecto, Sluice.Ecto.TestRepo,
    database: "sluice_ecto_test",
    username: System.get_env("PGUSER", "postgres"),
    password: System.get_env("PGPASSWORD", "postgres"),
    port: String.to_integer(System.get_env("PGPORT", "5432")),
    pool: Ecto.Adapters.SQL.Sandbox,
    log: false

  if socket do
    config :sluice_ecto, Sluice.Ecto.TestRepo, socket_dir: socket
  else
    config :sluice_ecto, Sluice.Ecto.TestRepo, hostname: "localhost"
  end

  config :sluice_ecto, Sluice.Ecto.SqliteRepo,
    database: Path.join(System.tmp_dir!(), "sluice_ecto_test.db"),
    pool: Ecto.Adapters.SQL.Sandbox,
    log: false

  # SLUICE_ECTO_ADAPTER=sqlite runs the tests on SQLite instead of Postgres,
  # to check the journal doesn't depend on Postgres features.
  test_repo =
    if System.get_env("SLUICE_ECTO_ADAPTER") == "sqlite",
      do: Sluice.Ecto.SqliteRepo,
      else: Sluice.Ecto.TestRepo

  config :sluice_ecto, test_repo: test_repo, ecto_repos: [test_repo]
end
