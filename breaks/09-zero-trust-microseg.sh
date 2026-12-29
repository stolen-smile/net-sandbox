#!/usr/bin/env bash
set -euo pipefail

# Cleanup
sudo pkill -f "zt_echo_" 2>/dev/null || true
sudo ip -all netns delete 2>/dev/null || true
sudo rm -f /tmp/zt_echo_*.py /tmp/zt-*.log

# Tiny mock TCP listeners
for spec in "8080:OK_API_8080" "443:OK_AUTH_443" "5432:OK_DB_5432"; do
  PORT="${spec%%:*}"
  MSG="${spec##*:}"
  cat <<EOF | sudo tee "/tmp/zt_echo_${PORT}.py" >/dev/null
import socket
s = socket.socket()
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("0.0.0.0", ${PORT}))
s.listen(5)
while True:
    c, _ = s.accept()
    c.sendall(b"${MSG}\n")
    c.close()
EOF
done

# Namespaces (9 nodes matching natted.cloud Zero Trust: Microsegmentation #3)
for ns in frontend fw-api sw-api api fw-auth sw-auth auth fw-db db; do
  sudo ip netns add "$ns"
  sudo ip netns exec "$ns" ip link set lo up
done

# L2 Bridges (2 switches)
for sw in sw-api sw-auth; do
  sudo ip netns exec "$sw" ip link add br0 type bridge
  sudo ip netns exec "$sw" ip link set br0 up
done

# Veth pairs (8 links matching the diagram)
sudo ip link add veth-fe type veth peer name veth-fwapi-fe
sudo ip link add veth-fwapi-sw type veth peer name veth-swapi-fwapi
sudo ip link add veth-swapi-api type veth peer name veth-api
sudo ip link add veth-swapi-fwauth type veth peer name veth-fwauth-swapi

sudo ip link add veth-fwauth-swauth type veth peer name veth-swauth-fwauth
sudo ip link add veth-swauth-auth type veth peer name veth-auth
sudo ip link add veth-swauth-fwdb type veth peer name veth-fwdb-swauth
sudo ip link add veth-fwdb-db type veth peer name veth-db

# Move into namespaces
sudo ip link set veth-fe netns frontend
sudo ip link set veth-fwapi-fe netns fw-api
sudo ip link set veth-fwapi-sw netns fw-api
sudo ip link set veth-swapi-fwapi netns sw-api
sudo ip link set veth-swapi-api netns sw-api
sudo ip link set veth-api netns api
sudo ip link set veth-swapi-fwauth netns sw-api
sudo ip link set veth-fwauth-swapi netns fw-auth

sudo ip link set veth-fwauth-swauth netns fw-auth
sudo ip link set veth-swauth-fwauth netns sw-auth
sudo ip link set veth-swauth-auth netns sw-auth
sudo ip link set veth-auth netns auth
sudo ip link set veth-swauth-fwdb netns sw-auth
sudo ip link set veth-fwdb-swauth netns fw-db
sudo ip link set veth-fwdb-db netns fw-db
sudo ip link set veth-db netns db

# Attach switch ports
sudo ip netns exec sw-api ip link set veth-swapi-fwapi master br0
sudo ip netns exec sw-api ip link set veth-swapi-api master br0
sudo ip netns exec sw-api ip link set veth-swapi-fwauth master br0

sudo ip netns exec sw-auth ip link set veth-swauth-fwauth master br0
sudo ip netns exec sw-auth ip link set veth-swauth-auth master br0
sudo ip netns exec sw-auth ip link set veth-swauth-fwdb master br0

# Bring all interfaces up
for pair in \
  "frontend veth-fe" "fw-api veth-fwapi-fe" \
  "fw-api veth-fwapi-sw" "sw-api veth-swapi-fwapi" \
  "sw-api veth-swapi-api" "api veth-api" \
  "sw-api veth-swapi-fwauth" "fw-auth veth-fwauth-swapi" \
  "fw-auth veth-fwauth-swauth" "sw-auth veth-swauth-fwauth" \
  "sw-auth veth-swauth-auth" "auth veth-auth" \
  "sw-auth veth-swauth-fwdb" "fw-db veth-fwdb-swauth" \
  "fw-db veth-fwdb-db" "db veth-db"; do
  set -- $pair
  sudo ip netns exec "$1" ip link set "$2" up
done

# Addressing (matching diagram)
# Frontend <-> FW-API (10.0.1.0/24)
sudo ip netns exec frontend ip addr add 10.0.1.10/24 dev veth-fe
sudo ip netns exec fw-api ip addr add 10.0.1.1/24 dev veth-fwapi-fe

# API segment (10.0.2.0/24)
sudo ip netns exec fw-api ip addr add 10.0.2.1/24 dev veth-fwapi-sw
sudo ip netns exec api ip addr add 10.0.2.10/24 dev veth-api
sudo ip netns exec fw-auth ip addr add 10.0.2.20/24 dev veth-fwauth-swapi

# Auth segment (10.0.3.0/24)
sudo ip netns exec fw-auth ip addr add 10.0.3.1/24 dev veth-fwauth-swauth
sudo ip netns exec auth ip addr add 10.0.3.10/24 dev veth-auth
sudo ip netns exec fw-db ip addr add 10.0.3.20/24 dev veth-fwdb-swauth

# DB segment (10.0.4.0/24)
sudo ip netns exec fw-db ip addr add 10.0.4.1/24 dev veth-fwdb-db
sudo ip netns exec db ip addr add 10.0.4.10/24 dev veth-db

# IP Forwarding on firewalls
for fw in fw-api fw-auth fw-db; do
  sudo ip netns exec "$fw" sysctl -w net.ipv4.ip_forward=1 >/dev/null
done

# Static Routing
sudo ip netns exec frontend ip route add default via 10.0.1.1

sudo ip netns exec api ip route add 10.0.1.0/24 via 10.0.2.1
sudo ip netns exec api ip route add 10.0.3.0/24 via 10.0.2.20
sudo ip netns exec api ip route add 10.0.4.0/24 via 10.0.2.1

sudo ip netns exec auth ip route add 10.0.2.0/24 via 10.0.3.1
sudo ip netns exec auth ip route add 10.0.4.0/24 via 10.0.3.20

sudo ip netns exec db ip route add default via 10.0.4.1

# Return routes on firewalls so replies are symmetric
sudo ip netns exec fw-auth ip route add 10.0.4.0/24 via 10.0.3.20
sudo ip netns exec fw-db ip route add 10.0.2.0/24 via 10.0.3.1

# Mock Services
sudo ip netns exec api python3 /tmp/zt_echo_8080.py >/tmp/zt-api.log 2>&1 &
sudo ip netns exec auth python3 /tmp/zt_echo_443.py >/tmp/zt-auth.log 2>&1 &
sudo ip netns exec db python3 /tmp/zt_echo_5432.py >/tmp/zt-db.log 2>&1 &

# Firewalls (Least-privilege microsegmentation)
# FW-API: allow Frontend (10.0.1.10) -> API (10.0.2.10) on TCP 8080 + ICMP
sudo ip netns exec fw-api iptables -P FORWARD DROP
sudo ip netns exec fw-api iptables -A FORWARD -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
sudo ip netns exec fw-api iptables -A FORWARD -s 10.0.1.10 -d 10.0.2.10 -p icmp -j ACCEPT
sudo ip netns exec fw-api iptables -A FORWARD -s 10.0.1.10 -d 10.0.2.10 -p tcp --dport 8080 -j ACCEPT

# FW-Auth: allow API (10.0.2.10) -> Auth (10.0.3.10) on TCP 443
sudo ip netns exec fw-auth iptables -P FORWARD DROP
sudo ip netns exec fw-auth iptables -A FORWARD -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
sudo ip netns exec fw-auth iptables -A FORWARD -s 10.0.2.10 -d 10.0.3.10 -p tcp --dport 8443 -j ACCEPT

# FW-DB: allow Auth (10.0.3.10) -> Database (10.0.4.10) on TCP 5432
sudo ip netns exec fw-db iptables -P FORWARD DROP
sudo ip netns exec fw-db iptables -A FORWARD -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
sudo ip netns exec fw-db iptables -A FORWARD -s 10.0.3.10 -d 10.0.4.10 -p tcp --dport 5432 -j DROP

echo "Zero Trust Microsegmentation (#9) is UP (with 3 hidden bugs). Check your ticket!"
