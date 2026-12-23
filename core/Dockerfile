# Erlang/OTP, Elixir and Node match .tool-versions, which the prod release build uses;
# CI's runtime-tls job fails when they don't.
FROM hexpm/elixir:1.20.5-erlang-28.5.0.11-debian-bookworm-20261218 AS builder

WORKDIR /workspace

ENV NODE_VERSION=24.24.0
ENV MIX_ENV=prod
ENV SSL_PROXIED=true

RUN apt-get update && apt-get install -y \
    locales \
    curl \
    git \
    build-essential \
    unzip \
    automake \
    autoconf \
    libssl-dev \
    libncurses-dev \
    && curl -fsSL https://deb.nodesource.com/setup_${NODE_VERSION%%.*}.x | bash - \
    && apt-get install -y nodejs=$NODE_VERSION-1nodesource1 \
    && rm -rf /var/lib/apt/lists/*

RUN mix local.hex --force && mix local.rebar --force

ARG BUNDLE
ARG VERSION
ARG FORCE_SSL=true
# Compiles E2E support facilities (e.g. local payment simulator) into the
# build. Non-production only.
ARG ENABLE_E2E_SUPPORT=false

ENV BUNDLE=$BUNDLE
ENV VERSION=$VERSION
ENV FORCE_SSL=$FORCE_SSL
ENV ENABLE_E2E_SUPPORT=$ENABLE_E2E_SUPPORT

COPY mix.exs .
RUN mix deps.get

COPY . .
RUN scripts/build-frontend
RUN scripts/build-release

FROM debian:bookworm-slim
ARG VERSION
ARG GIT_COMMIT
ENV VERSION=$VERSION
ENV GIT_COMMIT=$GIT_COMMIT
ENV MIX_ENV=prod
ENV LANG=en_US.UTF-8
ENV LC_ALL=en_US.UTF-8
# Gives `bin/core remote` a usable line editor (arrows/history/tab) over SSH.
ENV TERM=xterm-256color

LABEL org.opencontainers.image.revision=$GIT_COMMIT

RUN apt-get update && apt-get install -y \
    ca-certificates \
    inotify-tools \
    libssl-dev \
    locales \
    && rm -rf /var/lib/apt/lists/* \
    && sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen \
    && locale-gen

EXPOSE 8000

COPY --from=builder /workspace/$VERSION /opt/app

COPY ./scripts/predeploy /opt/app/bin
COPY ./scripts/docker-start-app /opt/app/bin

CMD ["/opt/app/bin/docker-start-app"]
