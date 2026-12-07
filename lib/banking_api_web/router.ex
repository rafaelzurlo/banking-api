defmodule BankingApiWeb.Router do
  @moduledoc """
  HTTP transport layer. Translates requests into `BankingApi.Ledger`
  calls and ledger results into HTTP responses. Holds no business rules.
  """

  use Plug.Router
  use Plug.ErrorHandler

  alias BankingApi.Ledger

  plug :match
  plug Plug.Parsers, parsers: [:json], json_decoder: Jason
  plug :dispatch

  post "/reset" do
    :ok = Ledger.reset()

    send_resp(conn, 200, "OK")
  end

  get "/balance" do
    with %{"account_id" => account_id} when is_binary(account_id) <- conn.query_params,
         {:ok, balance} <- Ledger.balance(account_id) do
      send_resp(conn, 200, Integer.to_string(balance))
    else
      {:error, reason} -> send_error(conn, reason)
      _invalid_params -> send_error(conn, :invalid_request)
    end
  end

  post "/event" do
    case handle_event(conn.body_params) do
      {:ok, body} ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp(201, Jason.encode!(body))

      {:error, reason} ->
        send_error(conn, reason)
    end
  end

  match _ do
    send_resp(conn, 404, "0")
  end

  @impl Plug.ErrorHandler
  def handle_errors(conn, _error), do: send_resp(conn, conn.status, "0")

  defp handle_event(%{"type" => "deposit", "destination" => destination, "amount" => amount})
       when is_binary(destination) do
    with {:ok, account} <- Ledger.deposit(destination, amount) do
      {:ok, %{destination: account}}
    end
  end

  defp handle_event(%{"type" => "withdraw", "origin" => origin, "amount" => amount})
       when is_binary(origin) do
    with {:ok, account} <- Ledger.withdraw(origin, amount) do
      {:ok, %{origin: account}}
    end
  end

  defp handle_event(%{
         "type" => "transfer",
         "origin" => origin,
         "destination" => destination,
         "amount" => amount
       })
       when is_binary(origin) and is_binary(destination) do
    Ledger.transfer(origin, destination, amount)
  end

  defp handle_event(_params), do: {:error, :invalid_request}

  defp send_error(conn, :account_not_found), do: send_resp(conn, 404, "0")
  defp send_error(conn, :insufficient_funds), do: send_resp(conn, 422, "0")
  defp send_error(conn, :invalid_amount), do: send_resp(conn, 400, "0")
  defp send_error(conn, :invalid_request), do: send_resp(conn, 400, "0")
end
