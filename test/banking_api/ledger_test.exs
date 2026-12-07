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

  describe "reset/0" do
    test "removes all accounts" do
      Ledger.deposit("100", 10)

      assert Ledger.reset() == :ok
      assert Ledger.balance("100") == {:error, :account_not_found}
    end
  end
end
