#!/bin/bash
# Tests an image with real containers: test/test.sh IMAGE [IMAGE TO UPDATE FROM]. Needs Docker and dig; Chrome is optional.
set -uo pipefail
IMAGE=$1; OLD=${2:-}; W=$(mktemp -d); BAD=0; N=ph-test-$$
trap 'docker rm -f $N $N-old >/dev/null 2>&1; docker volume rm $N $N-up >/dev/null 2>&1' EXIT
ok() { if [ "$1" = 0 ]; then echo "ok    $2"; else echo "FAIL  $2"; BAD=1; shift 2; [ $# -gt 0 ] && echo "      $*"; fi; }
# The rights and settings recommended in README.md
RIGHTS=(--cap-drop ALL); for c in CHOWN DAC_OVERRIDE FOWNER KILL NET_BIND_SERVICE SETFCAP SETGID SETUID SYS_NICE; do RIGHTS+=(--cap-add "$c"); done; RIGHTS+=(--pids-limit 300)
SET=(-e TZ=Europe/Lisbon -e FTLCONF_dns_upstreams=127.0.0.1#5335 -e FTLCONF_dns_dnssec=true -e FTLCONF_dns_listeningMode=ALL -e FTLCONF_webserver_port=80
  -e FTLCONF_webserver_interface_theme=default-dark -e FTLCONF_ntp_sync_active=false -e FTLCONF_ntp_ipv4_active=false -e FTLCONF_ntp_ipv6_active=false -e FTLCONF_webserver_api_password=)
# Two pretend sensors: the mainboard must not be taken for the processor
mkdir -p "$W/hwmon/hwmon0" "$W/hwmon/hwmon1"; echo acpitz > "$W/hwmon/hwmon0/name"; echo 46000 > "$W/hwmon/hwmon0/temp1_input"; echo k10temp > "$W/hwmon/hwmon1/name"; echo 61375 > "$W/hwmon/hwmon1/temp1_input"; chmod -R a+rX "$W"
healthy() { for _ in $(seq 60); do [ "$(docker inspect -f '{{.State.Health.Status}}' "$1")" = healthy ] && return 0; sleep 2; done; return 1; }
q() { docker exec "$N" dig +time=5 +tries=3 "$@"; }

echo "== new installation"
docker run -d --name $N "${RIGHTS[@]}" "${SET[@]}" -v $N:/etc/pihole -v "$W/hwmon:/sys/class/hwmon:ro" -p 127.0.0.1:8053:80 "$IMAGE" >/dev/null
healthy $N; ok $? "healthy with only the needed rights" "$(docker logs $N 2>&1 | tail -15)"
docker logs $N 2>&1 | grep -E 'is unknown|ERROR' | head -5 | sed 's/^/      log: /'
docker logs $N 2>&1 | grep -q 'is unknown'; [ $? = 1 ]; ok $? "Pi-hole knows every setting"
q @127.0.0.1 example.com | grep -q 'flags:.* ad[; ]'; ok $? "a signed name is checked (DNSSEC)"
q @127.0.0.1 dnssec-failed.org | grep -q SERVFAIL; ok $? "a wrongly signed name is refused"
q +tcp @127.0.0.1 example.org | grep -q NOERROR; ok $? "works over TCP"
UC="docker exec $N unbound-control -c /etc/unbound/unbound.conf.d/pihole.conf"; Z=$($UC list_auth_zones); echo "$Z" | grep -qE '^\..*serial [0-9]+' && ! echo "$Z" | grep -qi expired; ok $? "the root zone is here (hyperlocal)" "$Z"
$UC auth_zone_transfer . >/dev/null; sleep 5; $UC list_auth_zones | grep -qE 'serial [0-9]+' && docker exec $N test -s /var/lib/unbound/root.zone; ok $? "the root zone can be fetched again"
$UC flush_zone . >/dev/null; q @127.0.0.1 "no-such-ending-$$" SOA | grep -q NXDOMAIN; R=$($UC dump_infra | grep -cE '^(170.247.170.2|192.33.4.12|199.7.91.13|192.5.5.241|193.0.14.129|198.41.0.4|192.203.230.10|192.112.36.4|198.97.190.53|192.36.148.17|192.58.128.30|199.7.83.42|202.12.27.33) \. '); [ "$R" = 0 ]; ok $? "no root server was asked anything" "$($UC dump_infra | head -20)"
C=$(docker exec $N unbound-checkconf -o unwanted-reply-threshold /etc/unbound/unbound.conf.d/pihole.conf); [ "$C" = 10000000 ]; ok $? "forged answers empty the cache"
for a in 127.0.0.1 10.1.2.3 172.16.1.1 192.168.2.1 100.64.1.1; do [ -z "$(q +short @127.0.0.1 $a.nip.io)" ] || break; done && [ -n "$(q +short @127.0.0.1 9.9.9.9.nip.io)" ]; ok $? "a public name cannot point into the home network" "$a"
q @127.0.0.1 example.com | grep -q 'udp: 1232'; ok $? "answers stay within 1232 bytes"
A=$(docker top $N -eo pid,uid,args); echo "$A" | grep -qE '^ *[0-9]+ +1000 .*pihole-FTL no-daemon' && ! echo "$A" | grep -E '^ *[0-9]+ +0 ' | grep -qE 'pihole-FTL no-daemon$|unbound -d'; ok $? "Pi-hole and Unbound do not run as root" "$A"

echo "== temperature"
curl -s http://127.0.0.1:8053/api/info/sensors | grep -q '"cpu_temp":61.375'; ok $? "Pi-hole picks the processor's sensor" "$(curl -s http://127.0.0.1:8053/api/info/sensors | head -c 400)"
P=$(curl -sL http://127.0.0.1:8053/admin/); echo "$P" | grep -q '<span id="temperature"></span>'; ok $? "the place is in the page"
U=$(echo "$P" | grep -o '/[^"]*temperature.js[^"]*'); curl -sf "http://127.0.0.1:8053$U" | grep -q info/sensors; ok $? "the script is served ($U)"
if command -v google-chrome >/dev/null; then
  D=$(timeout 60 google-chrome --headless=new --no-sandbox --disable-gpu --virtual-time-budget=15000 --dump-dom http://127.0.0.1:8053/admin/ 2>/dev/null | grep -o '<span id="temperature".*' | head -1)
  echo "$D" | grep -q '61.4.*°C' && echo "$D" | grep -q text-red; ok $? "a browser shows 61.4 °C, red above the limit of 60" "$D"
fi

echo "== trouble"
docker exec $N healthcheck.sh; ok $? "health check passes"
U1=$(docker exec $N pidof unbound); docker exec $N kill -9 "$U1"; sleep 6; U2=$(docker exec $N pidof unbound); [ -n "$U2" ] && [ "$U1" != "$U2" ] && q @127.0.0.1 iana.org | grep -q NOERROR; ok $? "Unbound killed: it comes back by itself"
docker exec $N kill -STOP "$U2"; docker exec $N healthcheck.sh >/dev/null; [ $? != 0 ]; ok $? "Unbound hangs: the health check says so"; docker exec $N kill -CONT "$U2"
docker exec $N sh -c "$(docker exec $N crontab -l | grep updateGravity | cut -d' ' -f6-)"; docker exec $N grep -qi 'Building tree\|Done' /var/log/pihole/pihole_updateGravity.log; ok $? "the weekly list update works with these rights" "$(docker exec $N tail -5 /var/log/pihole/pihole_updateGravity.log)"
T=$SECONDS; docker stop -t 30 $N >/dev/null; [ $((SECONDS - T)) -lt 20 ] && [ "$(docker inspect -f '{{.State.ExitCode}}' $N)" = 0 ]; ok $? "stops cleanly" "$((SECONDS - T)) s, code $(docker inspect -f '{{.State.ExitCode}}' $N)"
docker start $N >/dev/null; healthy $N; ok $? "starts again"; docker rm -f $N >/dev/null

if [ -n "$OLD" ]; then
  echo "== update from $OLD"
  docker run -d --name $N-old --cap-add SYS_NICE --cap-add SYS_TIME --cap-add NET_ADMIN -e FTLCONF_dns_upstreams=127.0.0.1#5335 -e FTLCONF_dns_listeningMode=all -e FTLCONF_webserver_api_theme=default-dark -v $N-up:/etc/pihole "$OLD" >/dev/null
  healthy $N-old; ok $? "the old image runs"
  docker exec $N-old pihole-FTL --config dns.cnameRecords '["old.example.test,keep.example.test"]' >/dev/null; docker exec $N-old pihole-FTL --config dns.hosts '["10.1.2.3 keep.example.test"]' >/dev/null
  docker exec $N-old pihole deny blocked.example.test >/dev/null; docker exec $N-old pihole-FTL --config webserver.api.password 'Old-1' >/dev/null
  H=$(docker exec $N-old pihole-FTL --config webserver.api.pwhash); docker stop -t 30 $N-old >/dev/null
  docker run -d --name $N "${RIGHTS[@]}" "${SET[@]:0:$((${#SET[@]} - 2))}" -e FTLCONF_webserver_acl=+127.0.0.1 -v $N-up:/etc/pihole "$IMAGE" >/dev/null
  healthy $N; ok $? "the new image starts with the old data" "$(docker logs $N 2>&1 | tail -15)"
  [ "$(q +short @127.0.0.1 old.example.test | tail -1)" = 10.1.2.3 ]; ok $? "own names kept"
  [ "$(q +short @127.0.0.1 blocked.example.test)" = 0.0.0.0 ]; ok $? "own rules kept"
  [ "$(docker exec $N pihole-FTL --config webserver.api.pwhash)" = "$H" ] && [ -n "$H" ]; ok $? "password kept"
  [ "$(docker exec $N curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1/api/info/login)" = 200 ]; ok $? "website: open for the address in webserver.acl"
  I=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' $N); C=$(docker run --rm --entrypoint curl "$IMAGE" -s -m 5 -o /dev/null -w '%{http_code}' "http://$I/api/info/login"); [ "$C" != 200 ]; ok $? "website: closed for another container" "$C"
  docker run --rm --entrypoint dig "$IMAGE" +short "@$I" keep.example.test | grep -q 10.1.2.3; ok $? "names: still answered for another container"
fi
docker run --rm --entrypoint sh "$IMAGE" -c 'pihole-FTL -vv | head -3; unbound -V | head -1; cat /etc/alpine-release'
[ $BAD = 0 ] && echo "ALL TESTS PASSED" || echo "TESTS FAILED"; exit $BAD
