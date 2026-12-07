defmodule BankingApiWeb.RouterTest do
  # Requests go through the shared ledger process, so tests run serially.
  use ExUnit.Case, async: false

  import Plug.Test

  alias BankingApi.Ledger
  alias BankingApiWeb.Router

  setup do
    Ledger.reset()
  end

  describe "POST /reset" do
    test "removes all accounts and responds OK" do
      Ledger.deposit("100", 10)

      conn = request(:post, "/reset")

      assert conn.status == 200
      assert conn.resp_body == "OK"
      assert Ledger.balance("100") == {:error, :account_not_found}
    end
  end

  describe "GET /balance" do
    test "responds with the balance of an existing account" do
      Ledger.deposit("100", 20)

      conn = request(:get, "/balance?account_id=100")

      assert conn.status == 200
      assert conn.resp_body == "20"
    end

    test "responds 404 for a non-existing account without creating it" do
      conn = request(:get, "/balance?account_id=1234")

      assert conn.status == 404
      assert conn.resp_body == "0"
      assert Ledger.balance("1234") == {:error, :account_not_found}
    end

    test "does not change the balance" do
      Ledger.deposit("100", 20)

      request(:get, "/balance?account_id=100")
      request(:get, "/balance?account_id=100")

      assert Ledger.balance("100") == {:ok, 20}
    end

    test "responds 400 when account_id is missing" do
      conn = request(:get, "/balance")

      assert conn.status == 400
      assert conn.resp_body == "0"
    end
  end

  test "responds 404 for unknown routes" do
    conn = request(:get, "/unknown")

    assert conn.status == 404
    assert conn.resp_body == "0"
  end

  defp request(method, path, body \\ nil) do
    method
    |> conn(path, body && Jason.encode!(body))
    |> Plug.Conn.put_req_header("content-type", "application/json")
    |> Router.call(Router.init([]))
  end
end
