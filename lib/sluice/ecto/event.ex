defmodule Sluice.Ecto.Event do
  @moduledoc false
  # One journal row. The table name is configurable, so rows are written with
  # their source set at runtime (see Sluice.Ecto.Journal).

  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false
  schema "sluice_events" do
    field(:workflow_id, :string)
    field(:seq, :integer)
    field(:kind, :string)
    field(:parent_id, :string)
    field(:event, :binary)
    field(:inserted_at, :utc_datetime_usec)
  end

  @doc "The name of the unique index on (workflow_id, seq) for `table`."
  def unique_index(table), do: :"#{table}_workflow_id_seq_index"

  def changeset(event, attrs, table) do
    event
    |> cast(attrs, [:workflow_id, :seq, :kind, :parent_id, :event, :inserted_at])
    |> unique_constraint([:workflow_id, :seq], name: unique_index(table))
  end
end
