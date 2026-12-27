FROM tailscale/tailscale:v1.104.4 AS tailscale

FROM debian:bookworm-slim
ARG PACKAGES
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates jq $PACKAGES \
 && rm -rf /var/lib/apt/lists/*
COPY --from=tailscale /usr/local/bin/tailscaled /usr/local/bin/tailscale /usr/local/bin/
COPY build/apps/ /
COPY page/ apps.json /hub/page/
COPY --chmod=755 start.sh run-app.sh release.sh /hub/
CMD ["/hub/start.sh"]
