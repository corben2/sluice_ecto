defmodule SluiceEcto.MixProject do
  use Mix.Project

  def project do
    [
      app: :sluice_ecto,
      version: "0.1.0",
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      elixirc_paths: elixirc_paths(Mix.env()),
      deps: deps()
    ]
  end

  def application do
    [extra_applications: [:logger]]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp deps do
    [
      {:sluice, path: "../sluice"},
      {:ecto_sql, "~> 3.12"},
      {:postgrex, ">= 0.0.0", only: :test},
      {:ecto_sqlite3, ">= 0.0.0", only: :test}
    ]
  end
end
