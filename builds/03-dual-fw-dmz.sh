#!/usr/bin/env bash
set -euo pipefail

#clean up
sudo ip -all netns delete

sudo ip netns list

#namespace creation
sudo ip netns add wan-pc

sudo ip netns add fw-outer

sudo ip netns add sw-dmz
sudo ip netns exec sw-dmz ip link add br0 type bridge

sudo ip netns add dmz-web

sudo ip netns add fw-inner

sudo ip netns add lan-pc

#declaring vethes
sudo ip link add veth-wan-pc type veth peer name veth-fw-outer-a

sudo ip link add veth-fw-outer-b type veth peer name veth-sw-dmz-a

sudo ip link add veth-sw-dmz-b type veth peer name veth-fw-inner-a

sudo ip link add veth-sw-dmz-c type veth peer name veth-dmz-web

sudo ip link add veth-fw-inner-b type veth peer name veth-lan-pc

#wiring devices

sudo ip link set veth-wan-pc netns wan-pc

sudo ip link set veth-fw-outer-a netns fw-outer
sudo ip link set veth-fw-outer-b netns fw-outer

sudo ip link set veth-sw-dmz-a netns sw-dmz
sudo ip link set veth-sw-dmz-b netns sw-dmz
sudo ip link set veth-sw-dmz-c netns sw-dmz

sudo ip netns exec sw-dmz ip link set veth-sw-dmz-a master br0
sudo ip netns exec sw-dmz ip link set veth-sw-dmz-b master br0
sudo ip netns exec sw-dmz ip link set veth-sw-dmz-c master br0

sudo ip link set veth-dmz-web netns dmz-web

sudo ip link set veth-fw-inner-a netns fw-inner
sudo ip link set veth-fw-inner-b netns fw-inner

sudo ip link set veth-lan-pc netns lan-pc

#up interfaces
sudo ip netns exec wan-pc ip link set veth-wan-pc up
sudo ip netns exec fw-outer ip link set veth-fw-outer-a up
sudo ip netns exec fw-outer ip link set veth-fw-outer-b up

sudo ip netns exec sw-dmz ip link set veth-sw-dmz-a up
sudo ip netns exec sw-dmz ip link set veth-sw-dmz-b up
sudo ip netns exec sw-dmz ip link set veth-sw-dmz-c up
sudo ip netns exec sw-dmz ip link set br0 up

sudo ip netns exec dmz-web ip link set veth-dmz-web up
 
sudo ip netns exec fw-inner ip link set veth-fw-inner-a up
sudo ip netns exec fw-inner ip link set veth-fw-inner-b up

sudo ip netns exec lan-pc ip link set veth-lan-pc up

#lo interfaces up

sudo ip netns exec wan-pc ip link set lo up
sudo ip netns exec fw-outer ip link set lo up
sudo ip netns exec sw-dmz ip link set lo up
sudo ip netns exec dmz-web ip link set lo up
sudo ip netns exec fw-inner ip link set lo up
sudo ip netns exec lan-pc ip link set lo up

#adding IPs addresses to devices 
sudo ip netns exec wan-pc ip addr add 203.0.113.10/24 dev veth-wan-pc

sudo ip netns exec fw-outer ip addr add 203.0.113.1/24 dev veth-fw-outer-a
sudo ip netns exec fw-outer ip addr add 10.0.2.1/24 dev veth-fw-outer-b

sudo ip netns exec dmz-web ip addr add 10.0.2.10/24 dev veth-dmz-web

sudo ip netns exec fw-inner ip addr add 10.0.2.2/24 dev veth-fw-inner-a
sudo ip netns exec fw-inner ip addr add 10.0.1.1/24 dev veth-fw-inner-b

sudo ip netns exec lan-pc ip addr add 10.0.1.10/24 dev veth-lan-pc

#activating routing
sudo ip netns exec fw-outer sysctl -w net.ipv4.ip_forward=1

sudo ip netns exec fw-inner sysctl -w net.ipv4.ip_forward=1

#activating server on dmz-web
sudo ip netns exec dmz-web python3 -m http.server 80 >/tmp/srv-http.log 2>&1 &

#nat/dnat setup on fw-outer

sudo ip netns exec fw-outer iptables -t nat -A POSTROUTING -s 10.0.2.10/24 -o veth-fw-outer-a -j MASQUERADE 

sudo ip netns exec fw-outer iptables -t nat -A PREROUTING -i veth-fw-outer-a -p tcp --dport 8080 -j DNAT --to-destination 10.0.2.10:80

sudo ip netns exec fw-outer iptables -t nat -A PREROUTING -i veth-fw-outer-a -p icmp -j DNAT --to-destination 10.0.2.10

#Firewall setup
sudo ip netns exec fw-outer iptables -P FORWARD DROP
sudo ip netns exec fw-outer iptables -A FORWARD -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT

sudo ip netns exec fw-outer iptables -A FORWARD -d 10.0.2.10 -p tcp --dport 80 -j ACCEPT
sudo ip netns exec fw-outer iptables -A FORWARD -d 10.0.2.10 -p icmp -j ACCEPT

sudo ip netns exec fw-inner iptables -P FORWARD DROP
sudo ip netns exec fw-inner iptables -A FORWARD -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT

sudo ip netns exec fw-inner iptables -A FORWARD -s 10.0.1.10 -d 10.0.2.10 -p tcp --dport 80 -j ACCEPT
sudo ip netns exec fw-inner iptables -A FORWARD -s 10.0.1.10 -d 10.0.2.10 -p icmp -j ACCEPT

#routing

sudo ip netns exec lan-pc ip route add default via 10.0.1.1

sudo ip netns exec dmz-web ip route add default via 10.0.2.1

#demo
sudo ip netns exec wan-pc curl http://203.0.113.1:8080
sudo ip netns exec wan-pc ping -c 2 203.0.113.1
sudo ip netns exec lan-pc curl http://10.0.2.10
sudo ip netns exec lan-pc ping -c 2 10.0.2.10

sudo ip netns exec lan-pc ping -c 2 203.0.113.10
sudo ip netns exec dmz-web ping -c 2 10.0.1.10
sudo ip netns exec dmz-web ping -c 2 203.0.113.10

