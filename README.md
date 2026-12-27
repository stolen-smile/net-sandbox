# net-sandbox

Hands-on Linux networking lab built with network namespaces, `iproute2`, `iptables`, `tcpdump`, `dnsmasq`, `dhclient`, and `dig`. Focused on practicing routing, switching, NAT/DNAT, DHCP, DNS, firewalling, and live troubleshooting from scratch.

## Repository Structure

```bash
net-sandbox/
├── .devcontainer/
│   ├── devcontainer.json   # Codespace privileges (--privileged, NET_ADMIN)
│   └── Dockerfile          # Base Ubuntu image + networking tools
├── builds/                 # Reproducible topology blueprints
├── breaks/                 # Fault-injection & break/fix exercises
├── fails/                  # Deliberate failure simulations (e.g., L2 loops)
└── README.md
```

## Builds (`builds/`)
Working topologies built to practice core networking concepts:

* **`00-two-node-ping.sh`** — Minimal two-node setup to verify basic `veth` connectivity with `ping`.
* **`00b-three-node-router.sh`** — Three-node routed topology (`host ↔ router ↔ host`).
* **`00c-four-node-static-routing.sh`** — Four-node network using static routes across multiple subnets.
* **`00d-three-node-switch.sh`** — Three-node L2 topology connected via a Linux bridge switch.
* **`02-dnat-firewall.sh`** — Four-node setup (`server ↔ router ↔ router ↔ pc`) using NAT, DNAT, and firewall rules.
* **`03-dual-fw-dmz.sh`** — Dual-firewall DMZ topology using an L2 bridge (`sw-dmz` / `br0`) separating WAN, DMZ web server, and isolated Office LAN.
* **`04-dhcp-dns-dnsmasq.sh`** — Local LAN topology running `dnsmasq` for DHCP leases and DNS name resolution with namespace-isolated `resolv.conf`.
* **`05-routed-dhcp-nat.sh`** — Multi-tier routed topology (`client ↔ sw ↔ gw ↔ isp ↔ web-ext`) combining `dnsmasq` (DHCP + DNS), split WAN transit/external subnets, `MASQUERADE` NAT, DNAT, and stateful `FORWARD` rules.

## Fails (`fails/`)
Deliberate failure simulations:

* **`01-l2-broadcast-storm.sh`** — Three-switch, two-host topology simulating L2 ARP flooding / broadcast storms.

## Breaks (`breaks/`)
Deliberately broken topologies for live diagnosis and fixing:

* **`01-broken-edge.sh`** — 4-node edge network (`client ↔ isp ↔ fw ↔ web`) with hidden routing, NAT, and stateful firewall bugs.
* **`02-broken-dmz.sh`** — 4-node DMZ setup (`ext-pc ↔ r-isp ↔ edge-fw ↔ app`) combining broken routing, NAT, and DNAT rules.
* **`03-broken-dhcp-dns.sh`** — LAN topology with `dnsmasq` combining `iptables` DHCP drops (UDP/67), misconfigured DHCP DNS options, and mismatched DNS A records.
* **`breaks/04-small-office.sh`** — classic small office star topology with a central router/firewall, an L2 switch, Staff LAN, Guest Wi-Fi isolation, an internal web/intranet server, local `dnsmasq`, and an ISP/WAN link

## Quick Usage
```bash
# Clean up existing namespaces and daemons
sudo pkill dnsmasq 2>/dev/null || true
sudo ip -all netns delete

# Run a lab
bash builds/05-routed-dhcp-nat.sh

# Common diagnostic tools
sudo ip netns exec <ns> ip route
sudo ip netns exec <ns> ip link show type veth
sudo ip netns exec <ns> iptables -L FORWARD -n -v
sudo ip netns exec <ns> iptables -t nat -L -n -v
sudo ip netns exec <ns> tcpdump -ni <iface>

# DHCP & DNS diagnostics
sudo ip netns exec <ns> dhclient -v <iface>
sudo ip netns exec <ns> dig @<dns-ip> <hostname> +short
sudo ip netns exec <ns> dig @<dns-ip> -x <ip> +short
sudo ip netns exec <ns> ss -ulnp | grep -E ':67|:53'
ps aux | grep dnsmasq
cat /tmp/dnsmasq-gw.leases
```
