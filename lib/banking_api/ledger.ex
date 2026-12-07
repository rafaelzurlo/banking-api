defmodule BankingApi.Ledger do
  @moduledoc """
  In-memory store of account balances.

  All operations run inside a single process, so each one is applied
  atomically: concurrent requests are serialized and never observe or
  produce a partially updated state.
  """

  use GenServer

  @type account_id :: String.t()
  @type amount :: pos_integer()
  @type account :: %{id: account_id(), balance: non_neg_integer()}

  defguardp is_valid_amount(amount) when is_integer(amount) and amount > 0

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(_opts) do
    GenServer.start_link(__MODULE__, %{}, name: __MODULE__)
  end

  @doc "Removes all accounts."
  @spec reset() :: :ok
  def reset, do: GenServer.call(__MODULE__, :reset)

  @doc "Returns the balance of an existing account."
  @spec balance(account_id()) :: {:ok, non_neg_integer()} | {:error, :account_not_found}
  def balance(account_id), do: GenServer.call(__MODULE__, {:balance, account_id})

  @doc "Adds `amount` to the destination account, creating it if needed."
  @spec deposit(account_id(), amount()) :: {:ok, account()} | {:error, :invalid_amount}
  def deposit(destination, amount) when is_valid_amount(amount) do
    GenServer.call(__MODULE__, {:deposit, destination, amount})
  end

  def deposit(_destination, _amount), do: {:error, :invalid_amount}

  @impl true
  def init(accounts), do: {:ok, accounts}

  @impl true
  def handle_call(:reset, _from, _accounts), do: {:reply, :ok, %{}}

  def handle_call({:balance, account_id}, _from, accounts) do
    reply =
      case Map.fetch(accounts, account_id) do
        {:ok, balance} -> {:ok, balance}
        :error -> {:error, :account_not_found}
      end

    {:reply, reply, accounts}
  end

  def handle_call({:deposit, destination, amount}, _from, accounts) do
    accounts = Map.update(accounts, destination, amount, &(&1 + amount))

    {:reply, {:ok, account(accounts, destination)}, accounts}
  end

  defp account(accounts, id), do: %{id: id, balance: Map.fetch!(accounts, id)}
end
