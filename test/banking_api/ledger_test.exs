defmodule BankingApi.LedgerTest do
  # The ledger is a single named process shared by the whole app,
  # so tests touching it cannot run concurrently.
  use ExUnit.Case, async: false

  alias BankingApi.Ledger

  setup do
    Ledger.reset()
  end

  describe "balance/1" do
    test "returns an error for a non-existing account" do
      assert Ledger.balance("1234") == {:error, :account_not_found}
    end

    test "does not create the account it queries" do
      Ledger.balance("1234")

      assert Ledger.balance("1234") == {:error, :account_not_found}
    end
  end

  describe "deposit/2" do
    test "creates the account with the deposited amount" do
      assert Ledger.deposit("100", 10) == {:ok, %{id: "100", balance: 10}}
      assert Ledger.balance("100") == {:ok, 10}
    end

    test "adds the amount to an existing account" do
      Ledger.deposit("100", 10)

      assert Ledger.deposit("100", 10) == {:ok, %{id: "100", balance: 20}}
      assert Ledger.balance("100") == {:ok, 20}
    end

    test "rejects non-positive or non-integer amounts without changing state" do
      Ledger.deposit("100", 10)

      for amount <- [0, -5, 1.5, "10", nil] do
        assert Ledger.deposit("100", amount) == {:error, :invalid_amount}
      end

      assert Ledger.balance("100") == {:ok, 10}
    end
  end

  describe "withdraw/2" do
    test "subtracts the amount from an existing account" do
      Ledger.deposit("100", 20)

      assert Ledger.withdraw("100", 5) == {:ok, %{id: "100", balance: 15}}
      assert Ledger.balance("100") == {:ok, 15}
    end

    test "allows withdrawing the whole balance" do
      Ledger.deposit("100", 20)

      assert Ledger.withdraw("100", 20) == {:ok, %{id: "100", balance: 0}}
      assert Ledger.balance("100") == {:ok, 0}
    end

    test "returns an error for a non-existing account without creating it" do
      assert Ledger.withdraw("200", 10) == {:error, :account_not_found}
      assert Ledger.balance("200") == {:error, :account_not_found}
    end

    test "rejects a withdraw larger than the balance without changing state" do
      Ledger.deposit("100", 10)

      assert Ledger.withdraw("100", 11) == {:error, :insufficient_funds}
      assert Ledger.balance("100") == {:ok, 10}
    end

    test "rejects non-positive or non-integer amounts without changing state" do
      Ledger.deposit("100", 10)

      for amount <- [0, -5, 1.5, "10", nil] do
        assert Ledger.withdraw("100", amount) == {:error, :invalid_amount}
      end

      assert Ledger.balance("100") == {:ok, 10}
    end
  end

  describe "transfer/3" do
    test "moves the amount to a new destination account" do
      Ledger.deposit("100", 15)

      assert Ledger.transfer("100", "300", 15) ==
               {:ok, %{origin: %{id: "100", balance: 0}, destination: %{id: "300", balance: 15}}}

      assert Ledger.balance("100") == {:ok, 0}
      assert Ledger.balance("300") == {:ok, 15}
    end

    test "adds the amount to an existing destination account" do
      Ledger.deposit("100", 15)
      Ledger.deposit("300", 5)

      assert Ledger.transfer("100", "300", 10) ==
               {:ok, %{origin: %{id: "100", balance: 5}, destination: %{id: "300", balance: 15}}}

      assert Ledger.balance("100") == {:ok, 5}
      assert Ledger.balance("300") == {:ok, 15}
    end

    test "returns an error for a non-existing origin without creating any account" do
      assert Ledger.transfer("200", "300", 15) == {:error, :account_not_found}
      assert Ledger.balance("200") == {:error, :account_not_found}
      assert Ledger.balance("300") == {:error, :account_not_found}
    end

    test "rejects a transfer larger than the origin balance without changing state" do
      Ledger.deposit("100", 10)
      Ledger.deposit("300", 5)

      assert Ledger.transfer("100", "300", 11) == {:error, :insufficient_funds}
      assert Ledger.balance("100") == {:ok, 10}
      assert Ledger.balance("300") == {:ok, 5}
    end

    test "rejects non-positive or non-integer amounts without changing state" do
      Ledger.deposit("100", 10)

      for amount <- [0, -5, 1.5, "10", nil] do
        assert Ledger.transfer("100", "300", amount) == {:error, :invalid_amount}
      end

      assert Ledger.balance("100") == {:ok, 10}
      assert Ledger.balance("300") == {:error, :account_not_found}
    end
  end

  describe "reset/0" do
    test "removes all accounts" do
      Ledger.deposit("100", 10)

      assert Ledger.reset() == :ok
      assert Ledger.balance("100") == {:error, :account_not_found}
    end
  end

  describe "concurrent operations" do
    test "concurrent deposits are all applied" do
      run_concurrently(100, fn -> Ledger.deposit("100", 1) end)

      assert Ledger.balance("100") == {:ok, 100}
    end

    test "concurrent withdraws never overdraw the account" do
      Ledger.deposit("100", 50)

      results = run_concurrently(100, fn -> Ledger.withdraw("100", 1) end)

      assert Enum.count(results, &match?({:ok, _}, &1)) == 50
      assert Enum.count(results, &(&1 == {:error, :insufficient_funds})) == 50
      assert Ledger.balance("100") == {:ok, 0}
    end

    test "concurrent transfers in both directions preserve the total balance" do
      Ledger.deposit("100", 100)
      Ledger.deposit("300", 100)

      run_concurrently(200, fn i ->
        if rem(i, 2) == 0,
          do: Ledger.transfer("100", "300", 1),
          else: Ledger.transfer("300", "100", 1)
      end)

      {:ok, balance_100} = Ledger.balance("100")
      {:ok, balance_300} = Ledger.balance("300")

      assert balance_100 + balance_300 == 200
    end
  end

  defp run_concurrently(count, fun) when is_function(fun, 0) do
    run_concurrently(count, fn _i -> fun.() end)
  end

  defp run_concurrently(count, fun) do
    1..count
    |> Task.async_stream(fun, max_concurrency: count)
    |> Enum.map(fn {:ok, result} -> result end)
  end
end
