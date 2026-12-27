# ==============================================================================
# LAZARUS HOMELAB - ENTERPRISE DNS IMAGE
# Core: Pi-hole v6 + Unbound Hyperlocal
# Architecture: Multi-Arch (linux/amd64, linux/arm64, linux/arm/v7, linux/riscv64)
# ==============================================================================

# Official version, fixed. Dependabot opens a pull request for each new one; its tests must pass before it is published
FROM pihole/pihole:2026.12.0@sha256:dfc42061ef48df869b8ac128ff7a5d4af021d113419ac1458995f100f870d026

# 1. OCI IMAGE METADATA (ITIL Asset Management)
LABEL org.opencontainers.image.source="https://github.com/edino/pihole-unbound-hyperlocal"
LABEL org.opencontainers.image.description="Lazarus Homelab Enterprise DNS - Pi-hole v6 + Unbound"
LABEL maintainer="Edino De Souza Carvalho"

# 2. PACKAGE INJECTION
RUN apk upgrade --no-cache && \
    apk add --no-cache \
    unbound \
    unbound-libs \
    wget \
    nano \
    net-tools \
    sqlite \
    bind-tools

# 3. DNS ROOT HINTS
RUN wget -nv https://www.internic.net/domain/named.root -O /etc/unbound/root.hints && \
    grep -q 'A.ROOT-SERVERS.NET' /etc/unbound/root.hints

# The whole root zone (hyperlocal, RFC 8806), so that the first start needs no root server either.
# Unbound checks its checksum and signature (ZONEMD, RFC 8976) and refreshes it by itself
RUN install -o unbound -g unbound -m755 -d /var/lib/unbound && \
    wget -nv https://www.internic.net/domain/root.zone -O /var/lib/unbound/root.zone && \
    grep -qE '^\.[[:space:]].*ZONEMD' /var/lib/unbound/root.zone && \
    grep -qE '^com\.[[:space:]].*NS' /var/lib/unbound/root.zone && \
    chown unbound:unbound /var/lib/unbound/root.zone

# 4. UNBOUND CONFIGURATION, checked: a mistake stops the build
COPY unbound-pihole.conf /etc/unbound/unbound.conf.d/pihole.conf
RUN install -o unbound -g unbound -Dm755 -d /var/log/unbound && \
    unbound-checkconf /etc/unbound/unbound.conf.d/pihole.conf

# 5. TEMPERATURE IN THE SIDE BAR: own file, one line in Pi-hole's page. Stops the build when it no longer fits
COPY --chmod=0644 temperature.js /var/www/html/admin/scripts/js/temperature.js
COPY --chmod=0755 add-temperature.sh /tmp/add-temperature.sh
RUN /tmp/add-temperature.sh && rm /tmp/add-temperature.sh

# 6. LIFECYCLE MANAGEMENT
COPY --chmod=0755 unbound-entrypoint.sh /usr/bin/unbound-entrypoint.sh
COPY --chmod=0755 healthcheck.sh /usr/bin/healthcheck.sh

# 7. HEALTHCHECK (ITIL Service Availability): Pi-hole and Unbound
HEALTHCHECK --interval=60s --timeout=15s --start-period=60s --start-interval=5s \
    CMD healthcheck.sh

ENTRYPOINT ["unbound-entrypoint.sh"]
