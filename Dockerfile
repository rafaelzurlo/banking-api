FROM elixir:1.20.5-otp-29

ENV MIX_ENV=dev

WORKDIR /app

RUN mix local.hex --force && mix local.rebar --force

COPY mix.exs mix.lock* ./
RUN mix deps.get && mix deps.compile

COPY . .
RUN mix compile

CMD ["mix", "run", "--no-halt"]
