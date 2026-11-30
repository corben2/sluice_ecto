defmodule Sluice.Ecto.Migration do
  @moduledoc """
  Creates the table `Sluice.Ecto.Journal` writes to. Call it from a
  migration in your app:

      defmodule MyApp.Repo.Migrations.AddSluice do
        use Ecto.Migration

        def up, do: Sluice.Ecto.Migration.up()
        def down, do: Sluice.Ecto.Migration.down()
      end

  Both take `:table` and `:prefix`, matching the journal's options.
  """

  use Ecto.Migration

  @default_table "sluice_events"

  def up(opts \\ []) do
    table = Keyword.get(opts, :table, @default_table)
    prefix = Keyword.get(opts, :prefix)

    # Portable across Ecto's SQL adapters (Postgres, MySQL, SQLite, MSSQL):
    # bounded strings rather than text, so they can be indexed everywhere
    # (450 characters keeps SQL Server's index keys under its limit), and a
    # named unique index rather than a primary key, so `Sluice.Ecto.Journal`
    # can recognize a conflicting write on every adapter.
    create table(table, primary_key: false, prefix: prefix) do
      add(:workflow_id, :string, size: 450, null: false)
      add(:seq, :integer, null: false)
      add(:kind, :string, size: 32, null: false)
      add(:parent_id, :string, size: 450)
      add(:event, :binary, null: false)
      add(:inserted_at, :utc_datetime_usec, null: false)
    end

    create(
      unique_index(table, [:workflow_id, :seq],
        name: Sluice.Ecto.Event.unique_index(table),
        prefix: prefix
      )
    )

    # Finding unfinished workflows on boot looks up started and stopped rows.
    create(index(table, [:kind, :workflow_id], prefix: prefix))
    create(index(table, [:parent_id], prefix: prefix))
  end

  def down(opts \\ []) do
    table = Keyword.get(opts, :table, @default_table)
    drop(table(table, prefix: Keyword.get(opts, :prefix)))
  end
end
