#!/usr/bin/env bash
set -e

# Cleanup old namespaces if present
sudo ip -all netns delete 2>/dev/null || true

# Namespaces
sudo ip netns add ext-pc
sudo ip netns add r-isp
sudo ip netns add edge-fw
sudo ip netns add app

# Cables (veth pairs)
sudo ip link add veth-ext type veth peer name veth-isp-a
sudo ip link add veth-isp-b type veth peer name veth-fw-wan
sudo ip link add veth-fw-lan type veth peer name veth-app

# Wire into namespaces
sudo ip link set veth-ext netns ext-pc
sudo ip link set veth-isp-a netns r-isp
sudo ip link set veth-isp-b netns r-isp
sudo ip link set veth-fw-wan netns edge-fw
sudo ip link set veth-fw-lan netns edge-fw
sudo ip link set veth-app netns app

# IPs
sudo ip netns exec ext-pc ip addr add 203.0.113.50/24 dev veth-ext
sudo ip netns exec r-isp ip addr add 203.0.113.1/24 dev veth-isp-a
sudo ip netns exec r-isp ip addr add 198.51.100.2/24 dev veth-isp-b
sudo ip netns exec edge-fw ip addr add 198.51.100.1/24 dev veth-fw-wan
sudo ip netns exec edge-fw ip addr add 10.10.0.1/24 dev veth-fw-lan
sudo ip netns exec app ip addr add 10.10.0.10/24 dev veth-app

# Bring interfaces up
for ns in ext-pc r-isp edge-fw app; do
  sudo ip netns exec "$ns" ip link set lo up
done
sudo ip netns exec ext-pc ip link set veth-ext up
sudo ip netns exec r-isp ip link set veth-isp-a up
sudo ip netns exec r-isp ip link set veth-isp-b up
sudo ip netns exec edge-fw ip link set veth-fw-wan up
sudo ip netns exec edge-fw ip link set veth-fw-lan up
sudo ip netns exec app ip link set veth-app up

# Routing
sudo ip netns exec r-isp sysctl -w net.ipv4.ip_forward=1 >/dev/null
sudo ip netns exec edge-fw sysctl -w net.ipv4.ip_forward=1 >/dev/null

sudo ip netns exec ext-pc ip route add default via 203.0.113.1
sudo ip netns exec edge-fw ip route add default via 198.51.100.2
sudo ip netns exec app ip route add default via 10.10.0.2

# Web server on app
sudo ip netns exec app python3 -m http.server 80 >/tmp/app-http.log 2>&1 &

# NAT & DNAT on edge-fw
sudo ip netns exec edge-fw iptables -t nat -A POSTROUTING -s 10.10.0.0/24 -o veth-fw-lan -j MASQUERADE
sudo ip netns exec edge-fw iptables -t nat -A PREROUTING -i veth-fw-wan -p tcp --dport 80 -j DNAT --to-destination 10.10.0.10:80

# Firewall on edge-fw
sudo ip netns exec edge-fw iptables -P FORWARD DROP
sudo ip netns exec edge-fw iptables -A FORWARD -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
sudo ip netns exec edge-fw iptables -A FORWARD -d 10.10.0.10 -p tcp --dport 80 -j ACCEPT
sudo ip netns exec edge-fw iptables -A FORWARD -s 10.10.0.10 -p icmp -j ACCEPT

