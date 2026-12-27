#!/bin/sh
# Starts Unbound, then Pi-hole. Unbound is started again whenever it ends; the health check sees when it does not answer.
CONF=/etc/unbound/unbound.conf.d/pihole.conf

(
    while :; do
        /usr/sbin/unbound -d -c "$CONF"
        echo "  [!] Unbound ended (code $?), starting it again. Its log: /var/log/unbound/unbound.log"
        sleep 2
    done
) &

i=0
until dig +time=1 +tries=1 @127.0.0.1 -p 5335 localhost >/dev/null 2>&1; do
    i=$((i + 1))
    if [ "$i" -ge 10 ]; then echo "  [!] Unbound does not answer yet, Pi-hole starts anyway"; break; fi
    sleep 1
done
[ "$i" -lt 10 ] && echo "  [i] Unbound answers"

exec /usr/bin/start.sh
