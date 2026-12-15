#!/bin/sh
set -eu

host="${1:?usage: configure-host.sh hostA1|hostA2}"

case "$host" in
  hostA1|a1)
    leaf_id='01'
    host_id='a1'
    loopback='fcbb:bb00:a1::1'
    ;;
  hostA2|a2)
    leaf_id='02'
    host_id='a2'
    loopback='fcbb:bb00:a2::1'
    ;;
  *)
    echo "unsupported host: $host" >&2
    exit 2
    ;;
esac

ip link show dev vrfdefault >/dev/null 2>&1 || \
  ip link add dev vrfdefault type vrf table 254
ip link set dev vrfdefault up
sysctl -q -w net.vrf.strict_mode=1

ip -6 addr replace "$loopback/128" dev lo
ip -6 route replace local "$loopback/128" dev lo table 254

sysctl -q -w net.ipv6.conf.all.seg6_enabled=1
sysctl -q -w net.ipv6.conf.vrfdefault.seg6_enabled=1
for plane in 1 2 3 4 5 6 7 8; do
  iface="eth${plane}"
  ip link set dev "$iface" up
  plane_hex="$(printf '%02x' "$plane")"
  # Containerlab pins endpoint MACs; Linux generates this link-local address
  # automatically from the leaf MAC using its default EUI-64 address mode.
  leaf_peer="fe80::${leaf_id}ff:fe${plane_hex}:${host_id}00"
  # Route this plane's complete locator block to the directly attached leaf
  # over the matching plane interface, rather than via the management route.
  locator="fcbb:bb0${plane}::/32"
  ip -6 route replace "$locator" via "$leaf_peer" dev "$iface"
  sysctl -q -w "net.ipv6.conf.${iface}.seg6_enabled=1"
done

# Install both uDT46 SID forms for each plane as End.DT46 routes.
# vrfdefault uses table 254 (the default/main routing table).
for plane in 1 2 3 4 5 6 7 8; do
  for sid in "fcbb:bb0${plane}:fedd::/48" \
             "fcbb:bb0${plane}:${host_id}:fedd::/64"; do
    ip -6 route replace "$sid" encap seg6local action End.DT46 \
      vrftable 254 dev vrfdefault
  done
done
