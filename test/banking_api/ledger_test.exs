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

  describe "reset/0" do
    test "removes all accounts" do
      Ledger.deposit("100", 10)

      assert Ledger.reset() == :ok
      assert Ledger.balance("100") == {:error, :account_not_found}
    end
  end
end
