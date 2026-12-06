FROM elixir:1.20.5-otp-29

WORKDIR /app

RUN mix local.hex --force && mix local.rebar --force

COPY mix.exs mix.lock* ./
RUN mix deps.get

COPY . .

CMD ["mix", "run", "--no-halt"]
