#!/usr/bin/env bash
set -euo pipefail

# Cleanup
sudo pkill dnsmasq 2>/dev/null || true
sudo pkill -f "http.server" 2>/dev/null || true
sudo ip -all netns delete 2>/dev/null || true
sudo rm -f /tmp/dnsmasq-school.* /tmp/school-*.log

# Namespaces
for ns in admin student lab-pc portal core-gw isp ext-edu; do
  sudo ip netns add "$ns"
  sudo ip netns exec "$ns" ip link set lo up
done

# Veth pairs (hub-and-spoke centered on core-gw)
sudo ip link add veth-adm type veth peer name veth-gw-adm
sudo ip link add veth-stu type veth peer name veth-gw-stu
sudo ip link add veth-lab type veth peer name veth-gw-lab
sudo ip link add veth-prt type veth peer name veth-gw-prt
sudo ip link add veth-gw-wan type veth peer name veth-isp-gw
sudo ip link add veth-isp-ext type veth peer name veth-ext

# Move into namespaces
sudo ip link set veth-adm netns admin
sudo ip link set veth-gw-adm netns core-gw
sudo ip link set veth-stu netns student
sudo ip link set veth-gw-stu netns core-gw
sudo ip link set veth-lab netns lab-pc
sudo ip link set veth-gw-lab netns core-gw
sudo ip link set veth-prt netns portal
sudo ip link set veth-gw-prt netns core-gw
sudo ip link set veth-gw-wan netns core-gw
sudo ip link set veth-isp-gw netns isp
sudo ip link set veth-isp-ext netns isp
sudo ip link set veth-ext netns ext-edu

# Bring interfaces up
for ns_if in \
  "admin veth-adm" "core-gw veth-gw-adm" \
  "student veth-stu" "core-gw veth-gw-stu" \
  "lab-pc veth-lab" "core-gw veth-gw-lab" \
  "portal veth-prt" "core-gw veth-gw-prt" \
  "core-gw veth-gw-wan" "isp veth-isp-gw" \
  "isp veth-isp-ext" "ext-edu veth-ext"; do
  set -- $ns_if
  sudo ip netns exec "$1" ip link set "$2" up
done

# Addressing
sudo ip netns exec core-gw ip addr add 10.20.1.1/24 dev veth-gw-adm
sudo ip netns exec core-gw ip addr add 10.20.2.1/24 dev veth-gw-stu
sudo ip netns exec core-gw ip addr add 10.20.3.1/24 dev veth-gw-lab
sudo ip netns exec core-gw ip addr add 10.20.10.1/24 dev veth-gw-prt
sudo ip netns exec core-gw ip addr add 198.51.100.2/30 dev veth-gw-wan

sudo ip netns exec admin ip addr add 10.20.1.10/24 dev veth-adm
sudo ip netns exec admin ip route add default via 10.20.1.1

sudo ip netns exec student ip addr add 10.20.2.10/24 dev veth-stu
sudo ip netns exec student ip route add default via 10.20.2.1

sudo ip netns exec lab-pc ip addr add 10.20.3.10/24 dev veth-lab
sudo ip netns exec lab-pc ip route add default via 10.20.3.254

sudo ip netns exec portal ip addr add 10.20.10.10/24 dev veth-prt
sudo ip netns exec portal ip route add default via 10.20.10.1

sudo ip netns exec isp ip addr add 198.51.100.1/30 dev veth-isp-gw
sudo ip netns exec isp ip addr add 203.0.113.1/24 dev veth-isp-ext

sudo ip netns exec ext-edu ip addr add 203.0.113.50/24 dev veth-ext
sudo ip netns exec ext-edu ip route add default via 203.0.113.1

# Routing
sudo ip netns exec core-gw sysctl -w net.ipv4.ip_forward=1 >/dev/null
sudo ip netns exec isp sysctl -w net.ipv4.ip_forward=1 >/dev/null
sudo ip netns exec core-gw ip route add default via 198.51.100.1

# Services
sudo ip netns exec portal python3 -m http.server 80 >/tmp/school-portal.log 2>&1 &
sudo ip netns exec ext-edu python3 -m http.server 80 >/tmp/school-ext.log 2>&1 &

sudo ip netns exec portal dnsmasq \
  --interface=veth-prt \
  --bind-interfaces \
  --address=/portal.school.local/10.20.10.10 \
  --address=/edu.ext.local/203.0.113.50 \
  --no-resolv \
  --pid-file=/tmp/dnsmasq-school.pid \
  --log-facility=/tmp/dnsmasq-school.log

for ns in admin student lab-pc; do
  sudo mkdir -p "/etc/netns/$ns"
  echo "nameserver 10.20.10.10" | sudo tee "/etc/netns/$ns/resolv.conf" >/dev/null
done

# Firewall & NAT on core-gw
sudo ip netns exec core-gw iptables -P FORWARD DROP
sudo ip netns exec core-gw iptables -A FORWARD -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT

# Admin -> everywhere
sudo ip netns exec core-gw iptables -A FORWARD -i veth-gw-adm -j ACCEPT

# Shared portal & DNS for students and lab
sudo ip netns exec core-gw iptables -A FORWARD -i veth-gw-stu -o veth-gw-prt -p udp --dport 53 -j ACCEPT
sudo ip netns exec core-gw iptables -A FORWARD -i veth-gw-stu -o veth-gw-prt -p tcp --dport 80 -j ACCEPT
sudo ip netns exec core-gw iptables -A FORWARD -i veth-gw-lab -o veth-gw-prt -p udp --dport 53 -j ACCEPT
sudo ip netns exec core-gw iptables -A FORWARD -i veth-gw-lab -o veth-gw-prt -p tcp --dport 80 -j ACCEPT

# Lab -> WAN
sudo ip netns exec core-gw iptables -A FORWARD -i veth-gw-lab -o veth-gw-wan -j ACCEPT

# Student -> WAN (web only, block other outbound & admin)
sudo ip netns exec core-gw iptables -A FORWARD -i veth-gw-stu -o veth-gw-adm -j DROP
sudo ip netns exec core-gw iptables -A FORWARD -i veth-gw-stu -o veth-gw-wan -j DROP
sudo ip netns exec core-gw iptables -A FORWARD -i veth-gw-stu -o veth-gw-wan -p tcp --dport 80 -j ACCEPT

# NAT
sudo ip netns exec core-gw iptables -t nat -A POSTROUTING -o veth-gw-wan -j MASQUERADE

echo "School lab is UP (with hidden issues). Check your ticket!"
