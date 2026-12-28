#!/usr/bin/env bash
set -euo pipefail

# Cleanup
sudo pkill dnsmasq 2>/dev/null || true
sudo pkill -f "http.server" 2>/dev/null || true
sudo ip -all netns delete 2>/dev/null || true
sudo rm -f /tmp/dnsmasq-club.* /tmp/club-*.log

# Namespaces
for ns in pc1 pc2 cache sw-lan gw isp ext-player; do
  sudo ip netns add "$ns"
  sudo ip netns exec "$ns" ip link set lo up
done

# L2 bridge for PC Club LAN (star)
sudo ip netns exec sw-lan ip link add br0 type bridge
sudo ip netns exec sw-lan ip link set br0 up

# Veth pairs
sudo ip link add veth-pc1 type veth peer name veth-sw-pc1
sudo ip link add veth-pc2 type veth peer name veth-sw-pc2
sudo ip link add veth-cache type veth peer name veth-sw-cache
sudo ip link add veth-sw-gw type veth peer name veth-gw-lan
sudo ip link add veth-gw-wan type veth peer name veth-isp-gw
sudo ip link add veth-isp-ext type veth peer name veth-ext

# Move into namespaces
sudo ip link set veth-pc1 netns pc1
sudo ip link set veth-sw-pc1 netns sw-lan
sudo ip link set veth-pc2 netns pc2
sudo ip link set veth-sw-pc2 netns sw-lan
sudo ip link set veth-cache netns cache
sudo ip link set veth-sw-cache netns sw-lan
sudo ip link set veth-sw-gw netns sw-lan
sudo ip link set veth-gw-lan netns gw
sudo ip link set veth-gw-wan netns gw
sudo ip link set veth-isp-gw netns isp
sudo ip link set veth-isp-ext netns isp
sudo ip link set veth-ext netns ext-player

# Attach switch ports
sudo ip netns exec sw-lan ip link set veth-sw-pc1 master br0
sudo ip netns exec sw-lan ip link set veth-sw-pc2 master br0
sudo ip netns exec sw-lan ip link set veth-sw-cache master br0
sudo ip netns exec sw-lan ip link set veth-sw-gw master br0

# Bring interfaces up
for ns_if in \
  "pc1 veth-pc1" "pc2 veth-pc2" "cache veth-cache" \
  "sw-lan veth-sw-pc1" "sw-lan veth-sw-pc2" "sw-lan veth-sw-cache" "sw-lan veth-sw-gw" \
  "gw veth-gw-lan" "gw veth-gw-wan" \
  "isp veth-isp-gw" "isp veth-isp-ext" "ext-player veth-ext"; do
  set -- $ns_if
  sudo ip netns exec "$1" ip link set "$2" up
done

# Addressing
sudo ip netns exec gw ip addr add 192.168.50.1/24 dev veth-gw-lan
sudo ip netns exec gw ip addr add 198.51.100.2/30 dev veth-gw-wan

sudo ip netns exec cache ip addr add 192.168.50.10/24 dev veth-cache
sudo ip netns exec cache ip route add default via 192.168.50.1

sudo ip netns exec isp ip addr add 198.51.100.1/30 dev veth-isp-gw
sudo ip netns exec isp ip addr add 203.0.113.1/24 dev veth-isp-ext

sudo ip netns exec ext-player ip addr add 203.0.113.20/24 dev veth-ext
sudo ip netns exec ext-player ip route add default via 203.0.113.1

# Routing
sudo ip netns exec gw sysctl -w net.ipv4.ip_forward=1 >/dev/null
sudo ip netns exec isp sysctl -w net.ipv4.ip_forward=1 >/dev/null
sudo ip netns exec gw ip route add default via 198.51.100.1

# Services
# Local game stats / cache server on port 80
sudo ip netns exec cache python3 -m http.server 80 >/tmp/club-cache.log 2>&1 &
# External server / matchmaker mock on ext-player port 80
sudo ip netns exec ext-player python3 -m http.server 80 >/tmp/club-ext.log 2>&1 &

sudo ip netns exec gw dnsmasq \
  --interface=veth-gw-lan \
  --bind-interfaces \
  --dhcp-range=192.168.50.100,192.168.50.150,255.255.255.0,1h \
  --dhcp-option=option:router,192.168.50.1 \
  --dhcp-option=option:dns-server,192.168.50.1 \
  --address=/cache.club.local/192.168.50.10 \
  --address=/ext.club.local/203.0.113.20 \
  --no-resolv \
  --pid-file=/tmp/dnsmasq-club.pid \
  --dhcp-leasefile=/tmp/dnsmasq-club.leases \
  --log-facility=/tmp/dnsmasq-club.log

sudo mkdir -p /etc/netns/pc1 /etc/netns/pc2
echo "nameserver 192.168.50.1" | sudo tee /etc/netns/pc1/resolv.conf >/dev/null
echo "nameserver 192.168.50.1" | sudo tee /etc/netns/pc2/resolv.conf >/dev/null

# Firewall & NAT/DNAT on gw
sudo ip netns exec gw iptables -P FORWARD DROP
sudo ip netns exec gw iptables -A FORWARD -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
# LAN -> WAN
sudo ip netns exec gw iptables -A FORWARD -i veth-gw-lan -o veth-gw-wan -j ACCEPT
# Outbound NAT
sudo ip netns exec gw iptables -t nat -A POSTROUTING -o veth-gw-wan -j MASQUERADE
# Inbound DNAT (port-forward public 198.51.100.2:8080 -> cache 192.168.50.10:80)
sudo ip netns exec gw iptables -t nat -A PREROUTING -i veth-gw-wan -p tcp --dport 8080 -j DNAT --to-destination 192.168.50.10:80
# Allow forwarded traffic to cache
sudo ip netns exec gw iptables -A FORWARD -i veth-gw-wan -o veth-gw-lan -d 192.168.50.10 -p tcp --dport 8080 -j ACCEPT

# Pull DHCP on pc1 and pc2
sudo ip netns exec pc1 dhclient -v veth-pc1 >/tmp/club-dhcp1.log 2>&1 &
sudo ip netns exec pc2 dhclient -v veth-pc2 >/tmp/club-dhcp2.log 2>&1 &

echo "PC Club lab is UP (with hidden issues). Check your ticket!"

