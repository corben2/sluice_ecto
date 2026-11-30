# Sluice.Ecto

A [Sluice](../sluice) journal that stores workflow events in your database
through Ecto, so workflows survive crashes and restarts. The table and
queries use only portable Ecto features (no upserts, no Postgres-only types
or indexes), so any Ecto SQL adapter should work, including MSSQL. Tested
with PostgreSQL and SQLite.

## Setup

```elixir
# mix.exs
{:sluice_ecto, path: "../sluice_ecto"}

# config/config.exs
config :sluice, journal: {Sluice.Ecto.Journal, repo: MyApp.Repo}
```

Add a migration:

```elixir
defmodule MyApp.Repo.Migrations.AddSluice do
  use Ecto.Migration

  def up, do: Sluice.Ecto.Migration.up()
  def down, do: Sluice.Ecto.Migration.down()
end
```

Start your repo before Sluice, and resume unfinished workflows on boot:

```elixir
children = [MyApp.Repo, Sluice, ...]
{:ok, sup} = Supervisor.start_link(children, strategy: :one_for_one)
Sluice.resume_all()
```

## Tests

The tests need a Postgres they can create and drop a `sluice_ecto_test`
database on. By default that's `localhost:5432` as `postgres`/`postgres`;
override with `PGUSER`, `PGPASSWORD` and `PGPORT`, or set
`SLUICE_ECTO_SOCKET_DIR` to connect through a Unix socket directory.

`SLUICE_ECTO_ADAPTER=sqlite mix test` runs the same tests on SQLite, with
no server needed.
