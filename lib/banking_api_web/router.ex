defmodule BankingApiWeb.Router do
  @moduledoc """
  HTTP transport layer. Translates requests into `BankingApi.Ledger`
  calls and ledger results into HTTP responses. Holds no business rules.
  """

  use Plug.Router

  alias BankingApi.Ledger

  plug :match
  plug Plug.Parsers, parsers: [:json], json_decoder: Jason
  plug :dispatch

  post "/reset" do
    :ok = Ledger.reset()

    send_resp(conn, 200, "OK")
  end

  match _ do
    send_resp(conn, 404, "0")
  end
end
