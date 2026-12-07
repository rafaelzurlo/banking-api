# Banking API

A simple in-memory banking API built with Elixir, exposing two endpoints:
`GET /balance` and `POST /event` (deposit, withdraw and transfer).

## Requirements

- Docker with Docker Compose

Elixir and Erlang are not needed locally: everything runs in containers
(Elixir 1.20 / Erlang/OTP 29).

## Running

```bash
docker compose up --build
```

The API is available at `http://localhost:4000`.

### Exposing it publicly with ngrok

```bash
cp .env.example .env   # then set NGROK_AUTHTOKEN
docker compose --profile ngrok up --build
```

The tunnel only starts once the API is healthy. The public URL is shown in the
ngrok dashboard at `http://localhost:4040`.

## Testing

```bash
docker compose run --rm test
```

Quality checks (the same ones run by CI on every pull request):

```bash
docker compose run --rm test sh -c "mix format --check-formatted && mix credo --strict && mix dialyzer && mix coveralls"
```

## API

| Request | Success | Errors |
| --- | --- | --- |
| `POST /reset` | `200 OK` | |
| `GET /balance?account_id=100` | `200 20` | `404 0` account not found |
| `POST /event {"type":"deposit", "destination":"100", "amount":10}` | `201 {"destination": {"id":"100", "balance":10}}` | |
| `POST /event {"type":"withdraw", "origin":"100", "amount":5}` | `201 {"origin": {"id":"100", "balance":5}}` | `404 0` account not found, `422 0` insufficient funds |
| `POST /event {"type":"transfer", "origin":"100", "destination":"300", "amount":5}` | `201 {"origin": {...}, "destination": {...}}` | `404 0` origin not found, `422 0` insufficient funds |

Any invalid request (unknown event type, missing fields, non-positive or
non-integer amount, malformed JSON) responds `400 0`. Error bodies are always `0`.

## Project structure

```
lib/
  banking_api/
    application.ex   # supervision tree: Ledger, then the HTTP server
    ledger.ex        # business logic and in-memory state
  banking_api_web/
    router.ex        # HTTP layer: parses requests, maps results to responses
test/
  banking_api/ledger_test.exs        # unit tests for every business rule
  banking_api_web/router_test.exs    # endpoint tests and the full assignment flow
```

## Design decisions

- **In-memory state, no database.** Durability is not a requirement, so balances
  live in a map held by a single process.
- **`BankingApi.Ledger` is a GenServer.** Every operation runs inside that one
  process, so operations are serialized: a transfer debits the origin and credits
  the destination in a single step, and concurrent requests can never interleave
  or observe a half-applied change.
- **Business logic is separated from HTTP.** The ledger knows nothing about HTTP
  and returns `{:ok, result}` or `{:error, reason}`. The router validates the
  request shape and translates results into status codes, in one place.
- **Errors leave state untouched.** A failed withdraw or transfer returns the
  original state, and reading a balance never creates an account.
- **Amounts are positive integers.** Integers avoid floating point issues with
  money; anything else is rejected with `400`.
- **Insufficient funds respond `422`.** The spec does not cover this case; `422`
  separates a valid request that breaks a business rule from a malformed one.
- **Plug + Bandit instead of Phoenix.** Three routes do not need a framework.
