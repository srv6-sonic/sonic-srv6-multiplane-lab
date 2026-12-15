# 8-plane SRv6 SONiC lab

This lab contains a Containerlab topology and SONiC configuration for a
2-spine, 2-leaf fabric with eight planes. At startup, the lab applies each
switch's configuration to the running SONiC CONFIG_DB and saves it.

## Nodes and links

- SONiC VS switches: `leaf1`, `leaf2`, `spine11`, `spine12`
- Hosts: `hostA1`, `hostA2`
- Eight parallel planes use the same four SONiC switches.

![Two-spine, two-leaf, eight-plane SRv6 topology](images/srv6-multiplane-topology.png)

## Start and stop the lab

From the repository directory, deploy the lab with:

```bash
containerlab deploy -t topology.clab.yml
```

When finished, remove the lab containers and links with:

```bash
containerlab destroy -t topology.clab.yml
```

## Addressing

Each switch has one IPv6 loopback address:

| Node | Loopback0 address |
|---|---|
| leaf1 | `fcbb:bb00:1::1/128` |
| leaf2 | `fcbb:bb00:2::1/128` |
| spine11 | `fcbb:bb00:11::1/128` |
| spine12 | `fcbb:bb00:12::1/128` |

Each host has an IPv6 `/128` loopback address:

| Host | Loopback address |
|---|---|
| hostA1 | `fcbb:bb00:a1::1/128` |
| hostA2 | `fcbb:bb00:a2::1/128` |

Fabric links use IPv6 link-local addresses.

## SRv6 Locators

Each switch has one locator per plane. A locator identifies a node within its
plane and uses the format `fcbb:bb0P:<node-id>::/48`, where `P` is the plane
number (`01`–`08`) and the node ID is `1`, `2`, `11`, or `12`. For example,
leaf1's plane 1 locator is `fcbb:bb01:1::/48`; spine11's is
`fcbb:bb01:11::/48`.

## SRv6 uN SIDs

Each switch has one uN SID per plane. The uN SID uses the switch's locator
prefix; for example, leaf1's plane 1 uN SID is `fcbb:bb01:1::/48`.

## SRv6 uA SIDs

Each switch has a uA SID for each directly connected neighbor in every plane.
For example, leaf1's plane 1 uA toward spine11 is
`fcbb:bb01:fe11::/48`.

The uA SID uses `FE` followed by the adjacent node's two-digit ID. So a leaf
uses the spine ID (`11` or `12`), and a spine uses the leaf ID (`01` or `02`):

| Local node | Neighbor | uA SID | uN+uA SID |
|---|---|---|---|
| leaf1 | spine11 | `fcbb:bb0P:fe11::/48` | `fcbb:bb0P:1:fe11::/64` |
| spine11 | leaf1 | `fcbb:bb0P:fe01::/48` | `fcbb:bb0P:11:fe01::/64` |
| leaf1 | spine12 | `fcbb:bb0P:fe12::/48` | `fcbb:bb0P:1:fe12::/64` |
| spine12 | leaf1 | `fcbb:bb0P:fe01::/48` | `fcbb:bb0P:12:fe01::/64` |
| leaf2 | spine11 | `fcbb:bb0P:fe11::/48` | `fcbb:bb0P:2:fe11::/64` |
| spine11 | leaf2 | `fcbb:bb0P:fe02::/48` | `fcbb:bb0P:11:fe02::/64` |
| leaf2 | spine12 | `fcbb:bb0P:fe12::/48` | `fcbb:bb0P:2:fe12::/64` |
| spine12 | leaf2 | `fcbb:bb0P:fe02::/48` | `fcbb:bb0P:12:fe02::/64` |

The `fe01` and `fe02` SIDs are locally installed on both spines, where each
means “forward toward leaf1” or “forward toward leaf2” on that spine's own
adjacency. The uN+uA SID combines the local node's locator with the neighbor's
uA function.

## Host SRv6 Encapsulation

The ingress host encapsulates the original IPv6 packet in an outer IPv6
header. The outer destination carries the SRv6 path, and its plane block
(`fcbb:bb0P`) identifies the selected plane.

## Host uDT46 Decapsulation

Each host has two SIDs per plane for decapsulation: a uDT46 SID
(`fcbb:bb0P:fedd::/48`) and a combined uN+uDT46 SID
(`fcbb:bb0P:<host-id>:fedd::/64`).

## Example: hostA1 to hostA2 over Plane 2

hostA1 encapsulates a packet destined for `fcbb:bb00:a2::1` with the SID
carrier `fcbb:bb02:1:12:2:a2:fedd::`. Plane 2 is selected by `bb02`; the path
follows `hostA1 → leaf1 → spine12 → leaf2 → hostA2`. At hostA2, uDT46 removes
the outer header and delivers the packet.

## Lab files

- `topology.clab.yml` defines the fabric nodes and plane links.
- `configs/sonic/<node>/config_db.json` contains each switch's addressing,
  routes, locators, and SIDs.

## References

The link addressing and SRv6 configuration follow SONiC guidance for
[IPv6 link-local](https://github.com/sonic-net/SONiC/blob/master/doc/ipv6/ipv6_link_local.md)
and [static SRv6 configuration](https://github.com/sonic-net/SONiC/blob/master/doc/srv6/srv6_static_config_hld.md).
