# net-sandbox

Hands-on Linux networking lab built with network namespaces, `iproute2`, `iptables`, and `tcpdump`. Focused on practicing routing, switching, NAT/DNAT, firewalling, and live troubleshooting from scratch.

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

## Fails (`fails/`)
Deliberate failure simulations:

* **`01-l2-broadcast-storm.sh`** — Three-switch, two-host topology simulating L2 ARP flooding / broadcast storms.

## Breaks (`breaks/`)
Deliberately broken topologies for live diagnosis and fixing:

* **`01-broken-edge.sh`** — 4-node edge network (`client ↔ isp ↔ fw ↔ web`) with hidden routing, NAT, and stateful firewall bugs.
* **`02-broken-dmz.sh`** — 4-node DMZ setup (`ext-pc ↔ r-isp ↔ edge-fw ↔ app`) combining broken routing, NAT, and DNAT rules.

## Quick Usage
```bash
# Clean up existing namespaces
sudo ip -all netns delete

# Run a lab
bash builds/02-dnat-firewall.sh

# Common diagnostic tools
sudo ip netns exec <ns> ip route
sudo ip netns exec <ns> iptables -L FORWARD -n -v
sudo ip netns exec <ns> iptables -t nat -L -n -v
sudo ip netns exec <ns> tcpdump -ni <iface>
```
