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

  @doc "Subtracts `amount` from an existing account with enough funds."
  @spec withdraw(account_id(), amount()) ::
          {:ok, account()}
          | {:error, :invalid_amount | :account_not_found | :insufficient_funds}
  def withdraw(origin, amount) when is_valid_amount(amount) do
    GenServer.call(__MODULE__, {:withdraw, origin, amount})
  end

  def withdraw(_origin, _amount), do: {:error, :invalid_amount}

  @doc """
  Moves `amount` from an existing origin account to the destination account,
  creating the destination if needed. Both balances change in a single step.
  """
  @spec transfer(account_id(), account_id(), amount()) ::
          {:ok, %{origin: account(), destination: account()}}
          | {:error, :invalid_amount | :account_not_found | :insufficient_funds}
  def transfer(origin, destination, amount) when is_valid_amount(amount) do
    GenServer.call(__MODULE__, {:transfer, origin, destination, amount})
  end

  def transfer(_origin, _destination, _amount), do: {:error, :invalid_amount}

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
    accounts = credit(accounts, destination, amount)

    {:reply, {:ok, account(accounts, destination)}, accounts}
  end

  def handle_call({:withdraw, origin, amount}, _from, accounts) do
    case debit(accounts, origin, amount) do
      {:ok, accounts} -> {:reply, {:ok, account(accounts, origin)}, accounts}
      {:error, reason} -> {:reply, {:error, reason}, accounts}
    end
  end

  def handle_call({:transfer, origin, destination, amount}, _from, accounts) do
    case debit(accounts, origin, amount) do
      {:ok, accounts} ->
        accounts = credit(accounts, destination, amount)
        reply = %{origin: account(accounts, origin), destination: account(accounts, destination)}

        {:reply, {:ok, reply}, accounts}

      {:error, reason} ->
        {:reply, {:error, reason}, accounts}
    end
  end

  defp credit(accounts, id, amount) do
    Map.update(accounts, id, amount, &(&1 + amount))
  end

  defp debit(accounts, id, amount) do
    case Map.fetch(accounts, id) do
      {:ok, balance} when balance >= amount -> {:ok, Map.put(accounts, id, balance - amount)}
      {:ok, _balance} -> {:error, :insufficient_funds}
      :error -> {:error, :account_not_found}
    end
  end

  defp account(accounts, id), do: %{id: id, balance: Map.fetch!(accounts, id)}
end
