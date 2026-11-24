#!/bin/sh
set -eu
# Android keeps its default gateway in a per-network table, not the main table.
gateway=$(ip -4 route show table all | awk '$1 == "default" && $2 == "via" {print $3; exit}')
test -n "$gateway"
ip route replace default via "$gateway" dev eth0
# Explicit rules precede Android netd's policy tables.
cleanup() {
    ip rule del priority 100 2>/dev/null || true
    ip rule del priority 101 2>/dev/null || true
    ip rule del priority 102 2>/dev/null || true
    ip rule del priority 103 2>/dev/null || true
    ip rule del priority 104 2>/dev/null || true
    ip rule del priority 110 2>/dev/null || true
    ip -6 rule del priority 110 2>/dev/null || true
    ip route flush table 200 2>/dev/null || true
    ip -6 route flush table 200 2>/dev/null || true
}
cleanup
/usr/local/bin/sing-box run -c /etc/sing-box/config.json &
child=$!
trap 'kill "$child" 2>/dev/null || true; cleanup' EXIT
trap 'exit 0' TERM INT
n=0
until ip link show proxy0 >/dev/null 2>&1; do
    kill -0 "$child"
    n=$((n + 1))
    test "$n" -lt 30
    sleep 1
done
ip route replace default dev proxy0 table 200
server=$(jq -er '.outbounds[] | select(.tag == "upstream") | .server' /etc/sing-box/config.json)
server_ip=$(getent ahostsv4 "$server" | awk 'NR == 1 {print $1}')
test -n "$server_ip"
ip rule add priority 100 to "$server_ip/32" lookup main
ip rule add priority 101 to 127.0.0.0/8 lookup main
ip rule add priority 102 to 10.0.0.0/8 lookup main
ip rule add priority 103 to 172.16.0.0/12 lookup main
ip rule add priority 104 to 192.168.0.0/16 lookup main
ip rule add priority 110 lookup 200
ip -6 rule add priority 110 unreachable
wait "$child"
