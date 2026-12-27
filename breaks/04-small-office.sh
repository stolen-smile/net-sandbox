#!/usr/bin/env bash
set -euo pipefail

# Cleanup
sudo pkill dnsmasq 2>/dev/null || true
sudo pkill -f "http.server" 2>/dev/null || true
sudo ip -all netns delete 2>/dev/null || true
sudo rm -f /tmp/dnsmasq-office.* /tmp/office-*.log

# Namespaces
for ns in staff guest sw-staff router intranet isp ext-web; do
  sudo ip netns add "$ns"
  sudo ip netns exec "$ns" ip link set lo up
done

# L2 bridge for Staff LAN (star)
sudo ip netns exec sw-staff ip link add br0 type bridge
sudo ip netns exec sw-staff ip link set br0 up

# Veth pairs
sudo ip link add veth-staff type veth peer name veth-sw-s1
sudo ip link add veth-sw-r type veth peer name veth-r-staff
sudo ip link add veth-guest type veth peer name veth-r-guest
sudo ip link add veth-intra type veth peer name veth-r-intra
sudo ip link add veth-r-wan type veth peer name veth-isp-r
sudo ip link add veth-isp-ext type veth peer name veth-ext

# Move into namespaces
sudo ip link set veth-staff netns staff
sudo ip link set veth-sw-s1 netns sw-staff
sudo ip link set veth-sw-r netns sw-staff
sudo ip link set veth-r-staff netns router
sudo ip link set veth-guest netns guest
sudo ip link set veth-r-guest netns router
sudo ip link set veth-intra netns intranet
sudo ip link set veth-r-intra netns router
sudo ip link set veth-r-wan netns router
sudo ip link set veth-isp-r netns isp
sudo ip link set veth-isp-ext netns isp
sudo ip link set veth-ext netns ext-web

# Attach switch ports
sudo ip netns exec sw-staff ip link set veth-sw-s1 master br0
sudo ip netns exec sw-staff ip link set veth-sw-r master br0

# Bring interfaces up
for ns_if in \
  "staff veth-staff" "sw-staff veth-sw-s1" "sw-staff veth-sw-r" \
  "router veth-r-staff" "router veth-r-guest" "router veth-r-intra" "router veth-r-wan" \
  "guest veth-guest" "intranet veth-intra" \
  "isp veth-isp-r" "isp veth-isp-ext" "ext-web veth-ext"; do
  set -- $ns_if
  sudo ip netns exec "$1" ip link set "$2" up
done

# Addressing
sudo ip netns exec router ip addr add 10.10.10.1/24 dev veth-r-staff
sudo ip netns exec router ip addr add 10.10.20.1/24 dev veth-r-guest
sudo ip netns exec router ip addr add 10.10.30.1/24 dev veth-r-intra
sudo ip netns exec router ip addr add 198.51.100.2/30 dev veth-r-wan

sudo ip netns exec guest ip addr add 10.10.20.50/24 dev veth-guest
sudo ip netns exec guest ip route add default via 10.10.20.1

sudo ip netns exec intranet ip addr add 10.10.30.10/24 dev veth-intra
sudo ip netns exec intranet ip route add default via 10.10.30.1

sudo ip netns exec isp ip addr add 198.51.100.1/30 dev veth-isp-r
sudo ip netns exec isp ip addr add 203.0.113.1/24 dev veth-isp-ext

sudo ip netns exec ext-web ip addr add 203.0.113.10/24 dev veth-ext
sudo ip netns exec ext-web ip route add default via 203.0.113.1

# Routing
sudo ip netns exec router sysctl -w net.ipv4.ip_forward=1 >/dev/null
sudo ip netns exec isp sysctl -w net.ipv4.ip_forward=1 >/dev/null
sudo ip netns exec router ip route add default via 198.51.100.1

# Services
sudo ip netns exec intranet python3 -m http.server 80 >/tmp/office-intra.log 2>&1 &
sudo ip netns exec ext-web python3 -m http.server 80 >/tmp/office-ext.log 2>&1 &

sudo ip netns exec router dnsmasq \
  --interface=veth-r-staff \
  --bind-interfaces \
  --dhcp-range=10.10.10.50,10.10.10.100,255.255.255.0,1h \
  --dhcp-option=option:router,10.10.10.1 \
  --dhcp-option=option:dns-server,10.10.10.1 \
  --address=/intranet.office.local/10.10.30.20 \
  --address=/site.ext.local/203.0.113.10 \
  --no-resolv \
  --pid-file=/tmp/dnsmasq-office.pid \
  --dhcp-leasefile=/tmp/dnsmasq-office.leases \
  --log-facility=/tmp/dnsmasq-office.log

sudo mkdir -p /etc/netns/staff /etc/netns/guest
echo "nameserver 10.10.10.1" | sudo tee /etc/netns/staff/resolv.conf >/dev/null
echo "nameserver 10.10.10.1" | sudo tee /etc/netns/guest/resolv.conf >/dev/null

# Firewall & NAT on router
sudo ip netns exec router iptables -P FORWARD DROP
sudo ip netns exec router iptables -A FORWARD -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
# Staff -> Intranet & WAN
sudo ip netns exec router iptables -A FORWARD -i veth-r-staff -o veth-r-intra -p tcp --dport 80 -j ACCEPT
sudo ip netns exec router iptables -A FORWARD -i veth-r-staff -o veth-r-wan -j ACCEPT
# Guest -> WAN only (block intranet & staff)
sudo ip netns exec router iptables -A FORWARD -i veth-r-guest -o veth-r-intra -j DROP
sudo ip netns exec router iptables -A FORWARD -i veth-r-guest -o veth-r-staff -j DROP
sudo ip netns exec router iptables -A FORWARD -i veth-r-guest -o veth-r-wan -j ACCEPT

# NAT
sudo ip netns exec router iptables -t nat -A POSTROUTING -o veth-r-intra -j MASQUERADE

# Pull DHCP on staff
sudo ip netns exec staff dhclient -v veth-staff >/tmp/office-dhclient.log 2>&1 &

echo "Small office lab is UP (with hidden issues). Check your ticket!"
