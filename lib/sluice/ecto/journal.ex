defmodule Sluice.Ecto.Journal do
  @moduledoc """
  A `Sluice.Journal` that stores workflow events in a database through Ecto.

      config :sluice, journal: {Sluice.Ecto.Journal, repo: MyApp.Repo}

  Create the table with a migration (see `Sluice.Ecto.Migration`), and start
  your repo before `Sluice` in your supervision tree. On boot, resume
  workflows that were running when the application stopped:

      Sluice.resume_all()

  The table and queries use only portable Ecto features, so any Ecto SQL
  adapter should work. Tested with PostgreSQL and SQLite.

  ## Options

    * `:repo` (required) - your `Ecto.Repo`.
    * `:prefix` - the schema (Postgres) the table lives in.
    * `:table` - the table name. Defaults to `"sluice_events"`.

  Events are stored with `:erlang.term_to_binary/1` and read back with
  `:erlang.binary_to_term/1`, so only point this at a database you trust.
  Workflow ids must be strings.

  If the database fails, the callbacks return `{:error, exception}`, and
  the workflow stops with `{:error, {:journal, exception}}` without being
  marked finished, so it can be resumed once the database is back.
  """

  @behaviour Sluice.Journal

  import Ecto.Query

  @default_table "sluice_events"

  @impl true
  def append(opts, id, seq, event) when is_binary(id) do
    table = table(opts)

    row =
      %Sluice.Ecto.Event{}
      |> Ecto.put_meta(source: table, prefix: prefix(opts))
      |> Sluice.Ecto.Event.changeset(
        %{
          workflow_id: id,
          seq: seq,
          kind: kind(event),
          parent_id: parent_id(event),
          event: :erlang.term_to_binary(event),
          inserted_at: DateTime.utc_now()
        },
        table
      )

    # A write for a seq the workflow already has hits the unique index, which
    # every adapter reports as a constraint error, so this needs no
    # adapter-specific upsert.
    case repo(opts).insert(row) do
      {:ok, _} -> :ok
      {:error, %Ecto.Changeset{}} -> {:error, :conflict}
    end
  rescue
    # The database is unavailable or refused the query. Report it, so the
    # workflow stops with a journal error instead of crashing.
    error -> {:error, error}
  end

  def append(_opts, id, _seq, _event), do: {:error, {:id_must_be_a_string, id}}

  @impl true
  def load(opts, id) when is_binary(id) do
    query =
      from(e in table(opts),
        where: e.workflow_id == ^id,
        order_by: e.seq,
        select: {e.seq, e.event}
      )

    events =
      query
      |> repo(opts).all(prefix: prefix(opts))
      |> Enum.map(fn {seq, event} -> {seq, :erlang.binary_to_term(event)} end)

    {:ok, events}
  rescue
    # The database is unavailable or refused the query. Report it, so the
    # workflow stops with a journal error instead of crashing.
    error -> {:error, error}
  end

  def load(_opts, _id), do: {:ok, []}

  @impl true
  def incomplete(opts) do
    table = table(opts)

    stopped =
      from(t in table,
        where: t.workflow_id == parent_as(:started).workflow_id and t.kind == "stopped",
        select: 1
      )

    query =
      from(s in table,
        as: :started,
        where: s.kind == "started" and not exists(stopped),
        order_by: s.inserted_at,
        select: {s.workflow_id, s.event}
      )

    workflows =
      query
      |> repo(opts).all(prefix: prefix(opts))
      |> Enum.map(fn {id, event} ->
        {:started, module, _arg, parent} = :erlang.binary_to_term(event)
        %{id: id, module: module, parent: parent}
      end)

    {:ok, workflows}
  rescue
    # The database is unavailable or refused the query. Report it, so the
    # workflow stops with a journal error instead of crashing.
    error -> {:error, error}
  end

  defp kind(event), do: event |> elem(0) |> Atom.to_string()

  # Stored in its own column so the parent of a workflow is visible in SQL.
  defp parent_id({:started, _module, _arg, parent}) when is_binary(parent), do: parent
  defp parent_id(_event), do: nil

  defp repo(opts), do: Keyword.fetch!(opts, :repo)
  defp table(opts), do: Keyword.get(opts, :table, @default_table)
  defp prefix(opts), do: Keyword.get(opts, :prefix)
end
