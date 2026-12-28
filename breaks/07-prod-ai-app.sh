#!/usr/bin/env bash
set -euo pipefail

# Cleanup
sudo pkill dnsmasq 2>/dev/null || true
sudo pkill -f "http.server" 2>/dev/null || true
sudo pkill -f "tcp_echo_5432" 2>/dev/null || true
sudo ip -all netns delete 2>/dev/null || true
sudo rm -f /tmp/dnsmasq-prod.* /tmp/prod-*.log /tmp/tcp_echo_5432.py

# Tiny mock DB listener on TCP/5432
cat <<'EOF' | sudo tee /tmp/tcp_echo_5432.py >/dev/null
import socket
s = socket.socket()
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("0.0.0.0", 5432))
s.listen(5)
while True:
    c, _ = s.accept()
    c.sendall(b"OK_DB_5432\n")
    c.close()
EOF

# Namespaces
for ns in user isp ext-ai edge-fw api-gw app db dns; do
  sudo ip netns add "$ns"
  sudo ip netns exec "$ns" ip link set lo up
done

# Veth pairs (hub-and-spoke around edge-fw, split WAN via isp)
sudo ip link add veth-user type veth peer name veth-isp-u
sudo ip link add veth-ai type veth peer name veth-isp-ai
sudo ip link add veth-isp-fw type veth peer name veth-fw-wan

sudo ip link add veth-fw-dmz type veth peer name veth-gw
sudo ip link add veth-fw-app type veth peer name veth-app
sudo ip link add veth-fw-db type veth peer name veth-db
sudo ip link add veth-fw-dns type veth peer name veth-dns

# Move into namespaces
sudo ip link set veth-user netns user
sudo ip link set veth-isp-u netns isp
sudo ip link set veth-ai netns ext-ai
sudo ip link set veth-isp-ai netns isp
sudo ip link set veth-isp-fw netns isp
sudo ip link set veth-fw-wan netns edge-fw

sudo ip link set veth-fw-dmz netns edge-fw
sudo ip link set veth-gw netns api-gw
sudo ip link set veth-fw-app netns edge-fw
sudo ip link set veth-app netns app
sudo ip link set veth-fw-db netns edge-fw
sudo ip link set veth-db netns db
sudo ip link set veth-fw-dns netns edge-fw
sudo ip link set veth-dns netns dns

# Bring interfaces up
for ns_if in \
  "user veth-user" "isp veth-isp-u" \
  "ext-ai veth-ai" "isp veth-isp-ai" \
  "isp veth-isp-fw" "edge-fw veth-fw-wan" \
  "edge-fw veth-fw-dmz" "api-gw veth-gw" \
  "edge-fw veth-fw-app" "app veth-app" \
  "edge-fw veth-fw-db" "db veth-db" \
  "edge-fw veth-fw-dns" "dns veth-dns"; do
  set -- $ns_if
  sudo ip netns exec "$1" ip link set "$2" up
done

# Addressing
# External / WAN
sudo ip netns exec isp ip addr add 203.0.113.1/24 dev veth-isp-u
sudo ip netns exec user ip addr add 203.0.113.10/24 dev veth-user
sudo ip netns exec user ip route add default via 203.0.113.1

sudo ip netns exec isp ip addr add 198.51.100.1/24 dev veth-isp-ai
sudo ip netns exec ext-ai ip addr add 198.51.100.50/24 dev veth-ai
sudo ip netns exec ext-ai ip route add default via 198.51.100.1

sudo ip netns exec isp ip addr add 192.0.2.1/30 dev veth-isp-fw
sudo ip netns exec edge-fw ip addr add 192.0.2.2/30 dev veth-fw-wan

# Internal Tiers
sudo ip netns exec edge-fw ip addr add 10.30.1.1/24 dev veth-fw-dmz
sudo ip netns exec api-gw ip addr add 10.30.1.10/24 dev veth-gw
sudo ip netns exec api-gw ip route add default via 10.30.1.1

sudo ip netns exec edge-fw ip addr add 10.30.2.1/24 dev veth-fw-app
sudo ip netns exec app ip addr add 10.30.2.10/24 dev veth-app
sudo ip netns exec app ip route add default via 10.30.2.1

sudo ip netns exec edge-fw ip addr add 10.30.3.1/24 dev veth-fw-db
sudo ip netns exec db ip addr add 10.30.3.10/24 dev veth-db
sudo ip netns exec db ip route add default via 10.30.3.1

sudo ip netns exec edge-fw ip addr add 10.30.4.1/24 dev veth-fw-dns
sudo ip netns exec dns ip addr add 10.30.4.10/24 dev veth-dns
sudo ip netns exec dns ip route add default via 10.30.4.1

# Routing
sudo ip netns exec isp sysctl -w net.ipv4.ip_forward=1 >/dev/null
sudo ip netns exec edge-fw sysctl -w net.ipv4.ip_forward=1 >/dev/null
sudo ip netns exec edge-fw ip route add default via 192.0.2.1

# Services
# DMZ API Gateway (80)
sudo ip netns exec api-gw python3 -m http.server 80 >/tmp/prod-gw.log 2>&1 &
# App server (8080)
sudo ip netns exec app python3 -m http.server 8080 >/tmp/prod-app.log 2>&1 &
# Mock DB (5432)
sudo ip netns exec db python3 /tmp/tcp_echo_5432.py >/tmp/prod-db.log 2>&1 &
# External AI API (80)
sudo ip netns exec ext-ai python3 -m http.server 80 >/tmp/prod-ai.log 2>&1 &

# Internal DNS
sudo ip netns exec dns dnsmasq \
  --interface=veth-dns \
  --bind-interfaces \
  --address=/app.prod.local/10.30.2.10 \
  --address=/db.prod.local/10.30.3.10 \
  --address=/ai.external.local/198.51.100.50 \
  --no-resolv \
  --pid-file=/tmp/dnsmasq-prod.pid \
  --log-facility=/tmp/dnsmasq-prod.log

for ns in api-gw app db; do
  sudo mkdir -p "/etc/netns/$ns"
  echo "nameserver 10.30.4.10" | sudo tee "/etc/netns/$ns/resolv.conf" >/dev/null
done

# Firewall & NAT/DNAT on edge-fw
sudo ip netns exec edge-fw iptables -P FORWARD DROP
sudo ip netns exec edge-fw iptables -A FORWARD -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT

# Inbound public user -> DMZ api-gw (192.0.2.2:80 -> 10.30.1.10:80)
sudo ip netns exec edge-fw iptables -t nat -A PREROUTING -i veth-fw-wan -p tcp --dport 80 -j DNAT --to-destination 10.30.1.10:80
sudo ip netns exec edge-fw iptables -A FORWARD -i veth-fw-wan -o veth-fw-dmz -d 10.30.1.10 -p tcp --dport 80 -j ACCEPT

# DNS access from api-gw and app (UDP/53)
sudo ip netns exec edge-fw iptables -A FORWARD -i veth-fw-dmz -o veth-fw-dns -d 10.30.4.10 -p udp --dport 53 -j ACCEPT
sudo ip netns exec edge-fw iptables -A FORWARD -i veth-fw-app -o veth-fw-dns -d 10.30.4.10 -p udp --dport 53 -j ACCEPT

# DMZ api-gw -> app (8080)
sudo ip netns exec edge-fw iptables -A FORWARD -i veth-fw-dmz -o veth-fw-app -d 10.30.2.10 -p tcp --dport 8080 -j ACCEPT

# app -> db (5432)
sudo ip netns exec edge-fw iptables -A FORWARD -i veth-fw-app -o veth-fw-db -d 10.30.3.10 -p tcp --dport 5432 -j ACCEPT

# app -> external AI API (80)
sudo ip netns exec edge-fw iptables -A FORWARD -i veth-fw-app -o veth-fw-wan -p tcp --dport 80 -j ACCEPT

# NAT (outbound)
sudo ip netns exec edge-fw iptables -t nat -A POSTROUTING -o veth-fw-dmz -j MASQUERADE

# Explicitly block DMZ -> DB (least-privilege)
sudo ip netns exec edge-fw iptables -A FORWARD -i veth-fw-dmz -o veth-fw-db -j DROP

echo "Production AI App lab is UP (with hidden issues). Check your ticket!"
