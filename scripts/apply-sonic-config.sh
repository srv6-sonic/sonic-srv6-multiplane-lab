#!/bin/bash
set -euo pipefail

config_file="${1:?usage: apply-sonic-config.sh /path/to/config_db.json}"
attempt=0

until sonic-db-cli CONFIG_DB ping >/dev/null 2>&1; do
  attempt=$((attempt + 1))
  if [ "$attempt" -ge 90 ]; then
    echo "CONFIG_DB did not become ready" >&2
    exit 1
  fi
  sleep 2
done

sonic-cfggen -j "$config_file" --write-to-db
config save -y

# CONFIG_DB is applied after SONiC has created the data interfaces. Setting a
# MAC on an already-up interface does not reliably replace its existing
# automatic IPv6 link-local address, so wait for IntfMgr to apply each MAC and
# cycle that interface to regenerate the EUI-64 address from the configured MAC.
while IFS=$'\t' read -r interface mac expected_link_local; do
  [ -n "$interface" ] || continue

  attempt=0
  actual_mac=""
  until [ "${actual_mac,,}" = "${mac,,}" ]; do
    if [ -r "/sys/class/net/$interface/address" ]; then
      actual_mac="$(tr -d '\n' < "/sys/class/net/$interface/address")"
    fi
    if [ "${actual_mac,,}" = "${mac,,}" ]; then
      break
    fi
    attempt=$((attempt + 1))
    if [ "$attempt" -ge 60 ]; then
      echo "Timed out waiting for $interface MAC $mac (actual: ${actual_mac:-unavailable})" >&2
      exit 1
    fi
    sleep 1
  done

  ip link set dev "$interface" down
  ip link set dev "$interface" up

  attempt=0
  while ! ip -o -6 addr show dev "$interface" scope link | awk '{print $4}' | grep -Fxq "$expected_link_local/64"; do
    attempt=$((attempt + 1))
    if [ "$attempt" -ge 15 ]; then
      echo "Timed out waiting for $interface link-local $expected_link_local/64" >&2
      exit 1
    fi
    sleep 1
  done
done < <(python3 - "$config_file" <<'PY'
import ipaddress
import json
import sys

with open(sys.argv[1], encoding="utf-8") as config_file:
    config = json.load(config_file)

for interface, attributes in config.get("INTERFACE", {}).items():
    mac = attributes.get("mac_addr")
    if not mac:
        continue
    octets = bytes.fromhex(mac.replace(":", ""))
    iid = bytes((octets[0] ^ 0x02, *octets[1:3], 0xFF, 0xFE, *octets[3:]))
    link_local = ipaddress.IPv6Address(int.from_bytes(bytes.fromhex("fe80000000000000") + iid, "big"))
    print(f"{interface}\t{mac}\t{link_local}")
PY
)

# Enable IPv6 forwarding on existing and subsequently created interfaces.
sysctl -q -w net.ipv6.conf.all.forwarding=1
sysctl -q -w net.ipv6.conf.default.forwarding=1

# Provide the SRv6 virtual interface expected by the forwarding setup.
if ! ip link show dev sr0 >/dev/null 2>&1; then
  ip link add dev sr0 type dummy
fi
ip link set dev sr0 up
