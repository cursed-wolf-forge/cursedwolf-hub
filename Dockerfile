FROM tailscale/tailscale:v1.104.4 AS tailscale
FROM ghcr.io/kirsten-schelling/meal-roulette:latest AS meal-roulette
FROM ghcr.io/kirsten-schelling/cursedwolf-wiki:latest AS wiki

FROM debian:bookworm-slim
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates git openssh-client \
 && rm -rf /var/lib/apt/lists/*
COPY --from=tailscale /usr/local/bin/tailscaled /usr/local/bin/tailscale /usr/local/bin/
COPY --from=meal-roulette /usr/local/bin/sqlx /usr/local/bin/sqlx
COPY --from=meal-roulette /app/ /app/
COPY --from=wiki /wiki/server /wiki/known_hosts /wiki/
COPY page/ /hub/page/
COPY --chmod=755 start.sh /hub/start.sh
WORKDIR /app
CMD ["/hub/start.sh"]
