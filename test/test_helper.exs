repo = Application.fetch_env!(:sluice_ecto, :test_repo)

# Create the test database and table from scratch on every run.
_ = repo.__adapter__().storage_down(repo.config())
:ok = repo.__adapter__().storage_up(repo.config())
{:ok, _} = repo.start_link()
Ecto.Migrator.up(repo, 1, Sluice.Ecto.TestMigration, log: false)
Ecto.Adapters.SQL.Sandbox.mode(repo, :manual)

ExUnit.start()
