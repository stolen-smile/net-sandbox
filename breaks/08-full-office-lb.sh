#!/usr/bin/env bash
set -euo pipefail

# Cleanup
sudo pkill dnsmasq 2>/dev/null || true
sudo pkill -f "http.server" 2>/dev/null || true
sudo ip -all netns delete 2>/dev/null || true
sudo rm -f /tmp/dnsmasq-full.* /tmp/full-*.log /tmp/web1 /tmp/web2

# Distinct web pages so you can see which backend answered
sudo mkdir -p /tmp/web1 /tmp/web2
echo "HELLO_FROM_WEB_1 (10.0.3.10)" | sudo tee /tmp/web1/index.html >/dev/null
echo "HELLO_FROM_WEB_2 (10.0.3.11)" | sudo tee /tmp/web2/index.html >/dev/null

# Namespaces (10 nodes matching natted.cloud Full Office Network #12)
for ns in emp dhcp dns sw-off edge-fw sw-dmz lb sw-back web1 web2; do
  sudo ip netns add "$ns"
  sudo ip netns exec "$ns" ip link set lo up
done

# L2 Bridges (3 switches)
for sw in sw-off sw-dmz sw-back; do
  sudo ip netns exec "$sw" ip link add br0 type bridge
  sudo ip netns exec "$sw" ip link set br0 up
done

# Veth pairs (9 links matching the diagram)
sudo ip link add veth-emp type veth peer name veth-sw-emp
sudo ip link add veth-dhcp type veth peer name veth-sw-dhcp
sudo ip link add veth-dns type veth peer name veth-sw-dns
sudo ip link add veth-sw-fw type veth peer name veth-fw-lan

sudo ip link add veth-fw-dmz type veth peer name veth-dmz-fw
sudo ip link add veth-dmz-lb type veth peer name veth-lb-dmz

sudo ip link add veth-lb-back type veth peer name veth-bk-lb
sudo ip link add veth-bk-w1 type veth peer name veth-w1
sudo ip link add veth-bk-w2 type veth peer name veth-w2

# Move into namespaces
sudo ip link set veth-emp netns emp
sudo ip link set veth-sw-emp netns sw-off
sudo ip link set veth-dhcp netns dhcp
sudo ip link set veth-sw-dhcp netns sw-off
sudo ip link set veth-dns netns dns
sudo ip link set veth-sw-dns netns sw-off
sudo ip link set veth-sw-fw netns sw-off
sudo ip link set veth-fw-lan netns edge-fw

sudo ip link set veth-fw-dmz netns edge-fw
sudo ip link set veth-dmz-fw netns sw-dmz
sudo ip link set veth-dmz-lb netns sw-dmz
sudo ip link set veth-lb-dmz netns lb

sudo ip link set veth-lb-back netns lb
sudo ip link set veth-bk-lb netns sw-back
sudo ip link set veth-bk-w1 netns sw-back
sudo ip link set veth-w1 netns web1
sudo ip link set veth-bk-w2 netns sw-back
sudo ip link set veth-w2 netns web2

# Attach switch ports
sudo ip netns exec sw-off ip link set veth-sw-emp master br0
sudo ip netns exec sw-off ip link set veth-sw-dhcp master br0
sudo ip netns exec sw-off ip link set veth-sw-dns master br0
sudo ip netns exec sw-off ip link set veth-sw-fw master br0

sudo ip netns exec sw-dmz ip link set veth-dmz-fw master br0
sudo ip netns exec sw-dmz ip link set veth-dmz-lb master br0

sudo ip netns exec sw-back ip link set veth-bk-lb master br0
sudo ip netns exec sw-back ip link set veth-bk-w1 master br0
sudo ip netns exec sw-back ip link set veth-bk-w2 master br0

# Bring all interfaces up
for pair in \
  "emp veth-emp" "sw-off veth-sw-emp" \
  "dhcp veth-dhcp" "sw-off veth-sw-dhcp" \
  "dns veth-dns" "sw-off veth-sw-dns" \
  "sw-off veth-sw-fw" "edge-fw veth-fw-lan" \
  "edge-fw veth-fw-dmz" "sw-dmz veth-dmz-fw" \
  "sw-dmz veth-dmz-lb" "lb veth-lb-dmz" \
  "lb veth-lb-back" "sw-back veth-bk-lb" \
  "sw-back veth-bk-w1" "web1 veth-w1" \
  "sw-back veth-bk-w2" "web2 veth-w2"; do
  set -- $pair
  sudo ip netns exec "$1" ip link set "$2" up
done

# Addressing (matching diagram)
# Office LAN (192.168.1.0/24)
sudo ip netns exec edge-fw ip addr add 192.168.1.1/24 dev veth-fw-lan
sudo ip netns exec dhcp ip addr add 192.168.1.2/24 dev veth-dhcp
sudo ip netns exec dns ip addr add 192.168.1.3/24 dev veth-dns
sudo ip netns exec emp ip addr add 192.168.1.10/24 dev veth-emp
sudo ip netns exec emp ip route add default via 192.168.1.1

# DMZ (10.0.2.0/24)
sudo ip netns exec edge-fw ip addr add 10.0.2.1/24 dev veth-fw-dmz
sudo ip netns exec lb ip addr add 10.0.2.10/24 dev veth-lb-dmz
sudo ip netns exec lb ip route add default via 10.0.2.1

# Backend (10.0.3.0/24)
sudo ip netns exec lb ip addr add 10.0.3.1/24 dev veth-lb-back
sudo ip netns exec web1 ip addr add 10.0.3.10/24 dev veth-w1
sudo ip netns exec web1 ip route add default via 10.0.3.1
sudo ip netns exec web2 ip addr add 10.0.3.11/24 dev veth-w2
sudo ip netns exec web2 ip route add default via 10.0.3.10

# Forwarding
sudo ip netns exec edge-fw sysctl -w net.ipv4.ip_forward=1 >/dev/null
sudo ip netns exec lb sysctl -w net.ipv4.ip_forward=1 >/dev/null

# Services
sudo ip netns exec web1 python3 -m http.server 80 -d /tmp/web1 >/tmp/full-web1.log 2>&1 &
sudo ip netns exec web2 python3 -m http.server 80 -d /tmp/web2 >/tmp/full-web2.log 2>&1 &

# DNS Server (192.168.1.3)
sudo ip netns exec dns dnsmasq \
  --interface=veth-dns \
  --bind-interfaces \
  --address=/intranet.office/10.0.2.20 \
  --address=/api.office/10.0.2.10 \
  --no-resolv \
  --pid-file=/tmp/dnsmasq-full.pid \
  --log-facility=/tmp/dnsmasq-full.log

sudo mkdir -p /etc/netns/emp
echo "nameserver 192.168.1.3" | sudo tee /etc/netns/emp/resolv.conf >/dev/null

# DHCP Server (ready for new devices, unused by emp)
sudo ip netns exec dhcp dnsmasq \
  --interface=veth-dhcp \
  --bind-interfaces \
  --port=0 \
  --dhcp-range=192.168.1.50,192.168.1.100,255.255.255.0,1h \
  --dhcp-option=option:router,192.168.1.1 \
  --dhcp-option=option:dns-server,192.168.1.3 \
  --pid-file=/tmp/dnsmasq-full-dhcp.pid \
  --dhcp-leasefile=/tmp/dnsmasq-full-dhcp.leases \
  --log-facility=/tmp/full-dhcp.log

# Edge Firewall (allows only TCP 80, TCP 443, ICMP; drops everything else)
sudo ip netns exec edge-fw iptables -P FORWARD DROP
sudo ip netns exec edge-fw iptables -A FORWARD -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
sudo ip netns exec edge-fw iptables -A FORWARD -i veth-fw-lan -o veth-fw-dmz -p icmp -j ACCEPT
sudo ip netns exec edge-fw iptables -A FORWARD -i veth-fw-lan -o veth-fw-dmz -p tcp --dport 443 -j ACCEPT
sudo ip netns exec edge-fw iptables -A FORWARD -i veth-fw-lan -o veth-fw-dmz -p tcp --dport 8080 -j ACCEPT

# Load Balancer (round-robin DNAT 10.0.2.10:80 -> web1/web2:80 + SNAT back)
sudo ip netns exec lb iptables -t nat -A PREROUTING -i veth-lb-dmz -d 10.0.2.10 -p tcp --dport 80 -m statistic --mode nth --every 2 --packet 0 -j DNAT --to-destination 10.0.3.10:80
sudo ip netns exec lb iptables -t nat -A PREROUTING -i veth-lb-dmz -d 10.0.2.10 -p tcp --dport 80 -j DNAT --to-destination 10.0.3.11:80
sudo ip netns exec lb iptables -t nat -A POSTROUTING -o veth-lb-back -j MASQUERADE

echo "Full Office Network (#8) is UP (with 3 hidden bugs). Check your ticket!"
