#!/usr/bin/env bash
set -e

# Cleanup old state
sudo pkill dnsmasq 2>/dev/null || true
sudo ip -all netns delete 2>/dev/null || true
sudo rm -f /tmp/dnsmasq-gw.log /tmp/dnsmasq-gw.pid /tmp/dnsmasq-gw.leases /tmp/web-http.log

# Namespaces
sudo ip netns add client
sudo ip netns add sw
sudo ip netns add gw
sudo ip netns add web

# Bridge on sw
sudo ip netns exec sw ip link add br0 type bridge

# Veth pairs
sudo ip link add veth-client type veth peer name veth-sw-a
sudo ip link add veth-gw     type veth peer name veth-sw-b
sudo ip link add veth-web    type veth peer name veth-sw-c

# Wire into namespaces
sudo ip link set veth-client netns client
sudo ip link set veth-gw     netns gw
sudo ip link set veth-web    netns web
for p in veth-sw-a veth-sw-b veth-sw-c; do
  sudo ip link set "$p" netns sw
  sudo ip netns exec sw ip link set "$p" master br0
done

# Bring interfaces up
for ns in client sw gw web; do
  sudo ip netns exec "$ns" ip link set lo up
done
sudo ip netns exec sw ip link set br0 up
for p in veth-sw-a veth-sw-b veth-sw-c; do
  sudo ip netns exec sw ip link set "$p" up
done
sudo ip netns exec client ip link set veth-client up
sudo ip netns exec gw     ip link set veth-gw up
sudo ip netns exec web    ip link set veth-web up

# Static IPs
sudo ip netns exec gw  ip addr add 10.20.0.1/24 dev veth-gw
sudo ip netns exec web ip addr add 10.20.0.10/24 dev veth-web

# HTTP server on web
sudo ip netns exec web python3 -m http.server 80 >/tmp/web-http.log 2>&1 &

# dnsmasq on gw (DHCP + DNS)
sudo ip netns exec gw dnsmasq \
  --interface=veth-gw \
  --bind-interfaces \
  --dhcp-range=10.20.0.50,10.20.0.100,255.255.255.0,1h \
  --dhcp-option=option:router,10.20.0.1 \
  --dhcp-option=option:dns-server,10.20.0.99 \
  --address=/web.lab.local/10.20.0.20 \
  --address=/gw.lab.local/10.20.0.1 \
  --no-resolv \
  --pid-file=/tmp/dnsmasq-gw.pid \
  --dhcp-leasefile=/tmp/dnsmasq-gw.leases \
  --log-facility=/tmp/dnsmasq-gw.log

# Firewall on gw
sudo ip netns exec gw iptables -A INPUT -i veth-gw -p udp --dport 67 -j DROP

# Client resolver config
sudo mkdir -p /etc/netns/client
echo "nameserver 10.20.0.1" | sudo tee /etc/netns/client/resolv.conf >/dev/null

echo "Broken lab up! Start diagnosing:"
echo "  1. Open a second terminal: sudo ip netns exec sw tcpdump -ni br0 port 67 or port 68 or port 53"
echo "  2. Run: sudo ip netns exec client dhclient -v veth-client"