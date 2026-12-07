defmodule BankingApiWeb.RouterTest do
  # Requests go through the shared ledger process, so tests run serially.
  use ExUnit.Case, async: false

  import Plug.Test

  alias BankingApi.Ledger
  alias BankingApiWeb.Router

  setup do
    Ledger.reset()
  end

  # Mirrors the automated test suite from the assignment, step by step,
  # with state carried over between requests.
  test "full flow from the assignment test suite" do
    assert_response(request(:post, "/reset"), 200, "OK")

    assert_response(request(:get, "/balance?account_id=1234"), 404, "0")

    conn = request(:post, "/event", %{type: "deposit", destination: "100", amount: 10})
    assert_json_response(conn, 201, %{"destination" => %{"id" => "100", "balance" => 10}})

    conn = request(:post, "/event", %{type: "deposit", destination: "100", amount: 10})
    assert_json_response(conn, 201, %{"destination" => %{"id" => "100", "balance" => 20}})

    assert_response(request(:get, "/balance?account_id=100"), 200, "20")

    conn = request(:post, "/event", %{type: "withdraw", origin: "200", amount: 10})
    assert_response(conn, 404, "0")

    conn = request(:post, "/event", %{type: "withdraw", origin: "100", amount: 5})
    assert_json_response(conn, 201, %{"origin" => %{"id" => "100", "balance" => 15}})

    conn =
      request(:post, "/event", %{type: "transfer", origin: "100", amount: 15, destination: "300"})

    assert_json_response(conn, 201, %{
      "origin" => %{"id" => "100", "balance" => 0},
      "destination" => %{"id" => "300", "balance" => 15}
    })

    conn =
      request(:post, "/event", %{type: "transfer", origin: "200", amount: 15, destination: "300"})

    assert_response(conn, 404, "0")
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

  describe "POST /event with type deposit" do
    test "creates the account with the initial balance" do
      conn = request(:post, "/event", %{type: "deposit", destination: "100", amount: 10})

      assert conn.status == 201
      assert json_response(conn) == %{"destination" => %{"id" => "100", "balance" => 10}}
      assert Ledger.balance("100") == {:ok, 10}
    end

    test "adds the amount to an existing account" do
      Ledger.deposit("100", 10)

      conn = request(:post, "/event", %{type: "deposit", destination: "100", amount: 10})

      assert conn.status == 201
      assert json_response(conn) == %{"destination" => %{"id" => "100", "balance" => 20}}
      assert Ledger.balance("100") == {:ok, 20}
    end
  end

  describe "POST /event with type withdraw" do
    test "subtracts the amount from an existing account" do
      Ledger.deposit("100", 20)

      conn = request(:post, "/event", %{type: "withdraw", origin: "100", amount: 5})

      assert conn.status == 201
      assert json_response(conn) == %{"origin" => %{"id" => "100", "balance" => 15}}
      assert Ledger.balance("100") == {:ok, 15}
    end

    test "responds 404 for a non-existing account" do
      conn = request(:post, "/event", %{type: "withdraw", origin: "200", amount: 10})

      assert conn.status == 404
      assert conn.resp_body == "0"
      assert Ledger.balance("200") == {:error, :account_not_found}
    end

    test "responds 422 for insufficient funds without changing the balance" do
      Ledger.deposit("100", 10)

      conn = request(:post, "/event", %{type: "withdraw", origin: "100", amount: 11})

      assert conn.status == 422
      assert conn.resp_body == "0"
      assert Ledger.balance("100") == {:ok, 10}
    end
  end

  describe "POST /event with type transfer" do
    test "moves the amount between accounts" do
      Ledger.deposit("100", 15)

      conn =
        request(:post, "/event", %{
          type: "transfer",
          origin: "100",
          destination: "300",
          amount: 15
        })

      assert conn.status == 201

      assert json_response(conn) == %{
               "origin" => %{"id" => "100", "balance" => 0},
               "destination" => %{"id" => "300", "balance" => 15}
             }

      assert Ledger.balance("100") == {:ok, 0}
      assert Ledger.balance("300") == {:ok, 15}
    end

    test "responds 404 for a non-existing origin without creating accounts" do
      conn =
        request(:post, "/event", %{
          type: "transfer",
          origin: "200",
          destination: "300",
          amount: 15
        })

      assert conn.status == 404
      assert conn.resp_body == "0"
      assert Ledger.balance("300") == {:error, :account_not_found}
    end

    test "responds 422 for insufficient funds without changing balances" do
      Ledger.deposit("100", 10)

      conn =
        request(:post, "/event", %{
          type: "transfer",
          origin: "100",
          destination: "300",
          amount: 11
        })

      assert conn.status == 422
      assert conn.resp_body == "0"
      assert Ledger.balance("100") == {:ok, 10}
      assert Ledger.balance("300") == {:error, :account_not_found}
    end
  end

  describe "POST /event with invalid params" do
    test "responds 400 for invalid amounts without changing state" do
      Ledger.deposit("100", 10)

      for amount <- [0, -5, 1.5, "10", nil],
          event <- [
            %{type: "deposit", destination: "100"},
            %{type: "withdraw", origin: "100"},
            %{type: "transfer", origin: "100", destination: "300"}
          ] do
        conn = request(:post, "/event", Map.put(event, :amount, amount))

        assert conn.status == 400
        assert conn.resp_body == "0"
      end

      assert Ledger.balance("100") == {:ok, 10}
      assert Ledger.balance("300") == {:error, :account_not_found}
    end

    test "responds 400 for malformed events" do
      for event <- [
            %{},
            %{type: "unknown", destination: "100", amount: 10},
            %{type: "deposit", amount: 10},
            %{type: "deposit", destination: 100, amount: 10},
            %{type: "withdraw", amount: 10},
            %{type: "transfer", origin: "100", amount: 10}
          ] do
        conn = request(:post, "/event", event)

        assert conn.status == 400
        assert conn.resp_body == "0"
      end
    end
  end

  describe "requests with an invalid body" do
    test "responds 400 for malformed JSON" do
      conn = raw_request("{invalid", "application/json")

      assert_raise Plug.Parsers.ParseError, fn -> Router.call(conn, Router.init([])) end
      assert {400, _headers, "0"} = sent_resp(conn)
    end

    test "responds 415 for a non-JSON content type" do
      conn = raw_request("type=deposit", "text/plain")

      assert_raise Plug.Parsers.UnsupportedMediaTypeError, fn ->
        Router.call(conn, Router.init([]))
      end

      assert {415, _headers, "0"} = sent_resp(conn)
    end
  end

  test "responds 404 for unknown routes" do
    conn = request(:get, "/unknown")

    assert conn.status == 404
    assert conn.resp_body == "0"
  end

  defp raw_request(body, content_type) do
    :post
    |> conn("/event", body)
    |> Plug.Conn.put_req_header("content-type", content_type)
  end

  defp assert_response(conn, status, body) do
    assert conn.status == status
    assert conn.resp_body == body
  end

  defp assert_json_response(conn, status, body) do
    assert conn.status == status
    assert json_response(conn) == body
  end

  defp json_response(conn), do: Jason.decode!(conn.resp_body)

  defp request(method, path, body \\ nil) do
    method
    |> conn(path, body && Jason.encode!(body))
    |> Plug.Conn.put_req_header("content-type", "application/json")
    |> Router.call(Router.init([]))
  end
end
