#!/usr/bin/env bash
set -e

# Namespaces
sudo ip netns add client
sudo ip netns add isp
sudo ip netns add fw
sudo ip netns add web

# Cables (veth pairs)
sudo ip link add veth-cli type veth peer name veth-isp-a
sudo ip link add veth-isp-b type veth peer name veth-fw-wan
sudo ip link add veth-fw-lan type veth peer name veth-web

# Wire into namespaces
sudo ip link set veth-cli netns client
sudo ip link set veth-isp-a netns isp
sudo ip link set veth-isp-b netns isp
sudo ip link set veth-fw-wan netns fw
sudo ip link set veth-fw-lan netns fw
sudo ip link set veth-web netns web

# IPs
sudo ip netns exec client ip addr add 203.0.113.10/24 dev veth-cli
sudo ip netns exec isp ip addr add 203.0.113.1/24 dev veth-isp-a
sudo ip netns exec isp ip addr add 198.51.100.2/24 dev veth-isp-b
sudo ip netns exec fw ip addr add 198.51.100.1/24 dev veth-fw-wan
sudo ip netns exec fw ip addr add 10.0.1.1/24 dev veth-fw-lan
sudo ip netns exec web ip addr add 10.0.1.10/24 dev veth-web

# Bring interfaces up
for ns in client isp fw web; do
  sudo ip netns exec "$ns" ip link set lo up
done
sudo ip netns exec client ip link set veth-cli up
sudo ip netns exec isp ip link set veth-isp-a up
sudo ip netns exec isp ip link set veth-isp-b up
sudo ip netns exec fw ip link set veth-fw-wan up
sudo ip netns exec fw ip link set veth-fw-lan up
sudo ip netns exec web ip link set veth-web up

# Routing
sudo ip netns exec isp sysctl -w net.ipv4.ip_forward=1 >/dev/null
sudo ip netns exec fw sysctl -w net.ipv4.ip_forward=1 >/dev/null

sudo ip netns exec client ip route add default via 203.0.113.1
sudo ip netns exec web ip route add default via 10.0.1.1

# Web server
sudo ip netns exec web python3 -m http.server 80 >/tmp/web-http.log 2>&1 &

# NAT & DNAT on fw
sudo ip netns exec fw iptables -t nat -A POSTROUTING -s 10.0.1.0/24 -o veth-fw-lan -j MASQUERADE
sudo ip netns exec fw iptables -t nat -A PREROUTING -i veth-fw-wan -p tcp --dport 8080 -j DNAT --to-destination 10.0.1.10:80

# Firewall on fw
sudo ip netns exec fw iptables -P FORWARD DROP
sudo ip netns exec fw iptables -A FORWARD -d 10.0.1.10 -p tcp --dport 80 -j ACCEPT
sudo ip netns exec fw iptables -A FORWARD -s 10.0.1.10 -p icmp -j ACCEPT