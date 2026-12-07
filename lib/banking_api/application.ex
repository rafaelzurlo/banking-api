defmodule BankingApi.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      BankingApi.Ledger,
      {Bandit, plug: BankingApiWeb.Router, port: port()}
    ]

    opts = [strategy: :one_for_one, name: BankingApi.Supervisor]
    Supervisor.start_link(children, opts)
  end

  defp port, do: "PORT" |> System.get_env("4000") |> String.to_integer()
end
