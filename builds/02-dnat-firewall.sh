#!/usr/bin/env bash
set -euo pipefail

#clean up
sudo ip -all netns delete

sudo ip netns list


#namespace creation
sudo ip netns add srv
sudo ip netns add gw1
sudo ip netns add wan1
sudo ip netns add pc

#veth creation
sudo ip link add veth-srv type veth peer name veth-gw1a
sudo ip link add veth-gw1b type veth peer name veth-wan1a
sudo ip link add veth-wan1b type veth peer name veth-pc

#wiring namespaces
sudo ip link set veth-srv netns srv
sudo ip link set veth-gw1a netns gw1
sudo ip link set veth-gw1b netns gw1
sudo ip link set veth-wan1a netns wan1
sudo ip link set veth-wan1b netns wan1
sudo ip link set veth-pc netns pc



#ip addresses allocation

sudo ip netns exec srv ip addr add 10.0.0.10/24 dev veth-srv

sudo ip netns exec gw1 ip addr add 10.0.0.1/24 dev veth-gw1a
sudo ip netns exec gw1 ip addr add 203.0.113.1/24 dev veth-gw1b

sudo ip netns exec wan1 ip addr add 203.0.113.2/24 dev veth-wan1a
sudo ip netns exec wan1 ip addr add 198.51.100.1/24 dev veth-wan1b
sudo ip netns exec pc ip addr add 198.51.100.10/24 dev veth-pc

#flip the interface's administrative flags
sudo ip netns exec srv ip link set veth-srv up

sudo ip netns exec gw1 ip link set veth-gw1a up
sudo ip netns exec gw1 ip link set veth-gw1b up

sudo ip netns exec wan1 ip link set veth-wan1a up
sudo ip netns exec wan1 ip link set veth-wan1b up

sudo ip netns exec pc ip link set veth-pc up

sudo ip netns exec srv ip link set lo up
sudo ip netns exec gw1 ip link set lo up
sudo ip netns exec wan1 ip link set lo up
sudo ip netns exec pc ip link set lo up

#acivating routers
sudo ip netns exec gw1 sysctl -w net.ipv4.ip_forward=1
sudo ip netns exec wan1 sysctl -w net.ipv4.ip_forward=1

#setup of default gateways 
sudo ip netns exec srv ip route add default via 10.0.0.1
sudo ip netns exec gw1 ip route add default via 203.0.113.2

sudo ip netns exec pc ip route add default via 198.51.100.1

#firewall and nat/dnat setup
#Firewall: block forwarded traffic by default, allow return traffic
sudo ip netns exec gw1 iptables -P FORWARD DROP
sudo ip netns exec gw1 iptables -A FORWARD -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT

#DNAT (inbound): forward port 80 and ICMP hitting gw1's WAN interface to srv
sudo ip netns exec gw1 iptables -t nat -A PREROUTING -i veth-gw1b -p tcp --dport 80 -j DNAT --to-destination 10.0.0.10:80
sudo ip netns exec gw1 iptables -t nat -A PREROUTING -i veth-gw1b -p icmp -j DNAT --to-destination 10.0.0.10

#Firewall: allow the post-DNAT traffic through to srv
sudo ip netns exec gw1 iptables -A FORWARD -d 10.0.0.10 -p tcp --dport 80 -j ACCEPT
sudo ip netns exec gw1 iptables -A FORWARD -d 10.0.0.10 -p icmp -j ACCEPT

# NAT (outbound): rewrite srv's source IP to gw1's WAN IP on the way out
sudo ip netns exec gw1 iptables -t nat -A POSTROUTING -s 10.0.0.0/24 -o veth-gw1b -j MASQUERADE

#start server
sudo ip netns exec srv python3 -m http.server 80 >/tmp/srv-http.log 2>&1 &

#demo
sudo ip netns exec pc ping -c 2 203.0.113.1
sudo ip netns exec pc curl http://203.0.113.1

