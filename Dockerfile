# Copyright (c) 2026 MENZEEKO. Licensed under the Apache License 2.0 (see LICENSE).
# Najova Site for the BitQate Marketplace: serves a webNaja site with naja serve, with a panel at /panel.
# The image carries no Najova build: the first start installs the newest Release Candidate into /home/container/najova
# with najova.com/install.sh, the same way anyone installs it on a Linux server.
FROM caddy:2 AS caddy

FROM debian:trixie-slim
LABEL org.opencontainers.image.title="Najova Site" \
      org.opencontainers.image.description="Serves a website made with Najova, with a signed-in panel at /panel." \
      org.opencontainers.image.source="https://github.com/najova/najova-site" \
      org.opencontainers.image.url="https://najova.com" \
      org.opencontainers.image.licenses="Apache-2.0" \
      org.opencontainers.image.version="0.1.1"
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git unzip tini procps \
 && rm -rf /var/lib/apt/lists/* \
 && useradd --uid 988 --home-dir /home/container --create-home --shell /bin/sh container
COPY --from=caddy /usr/bin/caddy /usr/local/bin/caddy
COPY app /opt/najova-site
RUN chmod 0755 /opt/najova-site/start.sh
# BitQate keeps only /home/container between restarts: everything Najova, the site and the panel write goes there.
ENV HOME=/home/container \
    NAJOVA_HOME=/home/container/.najova \
    XDG_CONFIG_HOME=/home/container/.panel/caddy \
    XDG_DATA_HOME=/home/container/.panel/caddy
USER container
WORKDIR /home/container
ENTRYPOINT ["/usr/bin/tini", "--", "/opt/najova-site/start.sh"]
