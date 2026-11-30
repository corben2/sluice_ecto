defmodule Sluice.Ecto.TestRepo do
  @moduledoc false
  use Ecto.Repo, otp_app: :sluice_ecto, adapter: Ecto.Adapters.Postgres
end

defmodule Sluice.Ecto.SqliteRepo do
  @moduledoc false
  use Ecto.Repo, otp_app: :sluice_ecto, adapter: Ecto.Adapters.SQLite3
end

defmodule Sluice.Ecto.TestMigration do
  @moduledoc false
  use Ecto.Migration
  def up, do: Sluice.Ecto.Migration.up()
  def down, do: Sluice.Ecto.Migration.down()
end
