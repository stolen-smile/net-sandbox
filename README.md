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

## Breaks (Blind Diagnostics)

Realistic organization-style topologies with injected faults. Run the script, diagnose from symptoms only, and verify against the acceptance criteria.

| Script | Topology / Scenario | Key Components |
| --- | --- | --- |
| `breaks/04-small-office.sh` | Small office (Star) | `staff` (DHCP), `sw-staff` bridge, `guest` isolation, `intranet`, `router` (`dnsmasq` + `MASQUERADE`), `isp` ↔ `ext-web` |
| `breaks/05-pc-club.sh` | PC club / gaming cafe (Star + Port-Forward) | `pc1`/`pc2` (DHCP), `sw-lan` bridge, `cache` (`:80`), `gw` (`MASQUERADE` + `DNAT :8080 -> :80`), `isp` ↔ `ext-player` |
| `breaks/06-school.sh` | Segmented school (Hub-and-Spoke) | `admin`, `student`, `lab-pc`, shared `portal` (HTTP + `dnsmasq`), `core-gw`, `isp` ↔ `ext-edu` |
| `breaks/07-prod-ai-app.sh` | Three-tier production AI app (Microsegmented) | `user`, `ext-ai`, `isp`, `edge-fw`, DMZ `api-gw` (`:80`), `app` (`:8080`), `db` (`:5432`), `dns` (`:53`) |
| `breaks/08-full-office-lb.sh` | Full office + L4 Load Balancer | `emp`, `dhcp`, `dns`, `sw-off`, `edge-fw`, `sw-dmz`, `lb` (`:80` round-robin DNAT), `sw-back`, `web1`, `web2` |
| `breaks/09-zero-trust-microseg.sh` | Zero Trust microsegmentation | `frontend` → `fw-api` → `api` → `fw-auth` → `auth` → `fw-db` → `db` (service-boundary firewalls + strict routing) |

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
