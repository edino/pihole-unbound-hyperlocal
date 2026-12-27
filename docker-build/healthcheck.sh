#!/bin/sh
# Healthy: Pi-hole and Unbound both answer. Both questions are answered inside the container,
# so a broken internet connection alone does not make it unhealthy.
port=$(pihole-FTL --config dns.port)
dig +short +norecurse +time=3 +tries=1 -p "$port" @127.0.0.1 pi.hole | grep -q '^[0-9]' || { echo "Pi-hole does not answer"; exit 1; }
dig +short +time=3 +tries=1 -p 5335 @127.0.0.1 localhost | grep -q '^127' || { echo "Unbound does not answer"; exit 1; }
