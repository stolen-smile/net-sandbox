#!/usr/bin/env bash
set -euo pipefail

#clean up
sudo ip -all netns delete

sudo pkill dnsmasq 2>/dev/null || true
sudo rm -f /tmp/dnsmasq-gw.log /tmp/dnsmasq-gw.pid /tmp/dnsmasq-gw.leases /tmp/srv-http.log

sudo ip netns list


#namespace creation
sudo ip netns add client

sudo ip netns add gw

sudo ip netns add sw
sudo ip netns exec sw ip link add br0 type bridge

sudo ip netns add web

#declaring vethes
sudo ip link add veth-client type veth peer name veth-sw-a

sudo ip link add veth-gw type veth peer name veth-sw-b

sudo ip link add veth-web type veth peer name veth-sw-c

#wiring devices

sudo ip link set veth-client netns client

sudo ip link set veth-gw netns gw

sudo ip link set veth-sw-a netns sw
sudo ip link set veth-sw-b netns sw
sudo ip link set veth-sw-c netns sw

sudo ip netns exec sw ip link set veth-sw-a master br0
sudo ip netns exec sw ip link set veth-sw-b master br0
sudo ip netns exec sw ip link set veth-sw-c master br0

sudo ip link set veth-web netns web

#up interfaces
sudo ip netns exec client ip link set veth-client up

sudo ip netns exec sw ip link set veth-sw-a up
sudo ip netns exec sw ip link set veth-sw-b up
sudo ip netns exec sw ip link set veth-sw-c up
sudo ip netns exec sw ip link set br0 up

sudo ip netns exec web ip link set veth-web up
 
sudo ip netns exec gw ip link set veth-gw up

#lo interfaces up

sudo ip netns exec client ip link set lo up
sudo ip netns exec gw ip link set lo up
sudo ip netns exec sw ip link set lo up
sudo ip netns exec web ip link set lo up

#adding IPs addresses to devices 

sudo ip netns exec gw ip addr add 10.20.0.1/24 dev veth-gw

sudo ip netns exec web ip addr add 10.20.0.10/24 dev veth-web

#activating server on web
sudo ip netns exec web python3 -m http.server 80 >/tmp/srv-http.log 2>&1 &

#dhcp

sudo ip netns exec gw dnsmasq \
  --interface=veth-gw \
  --bind-interfaces \
  --dhcp-range=10.20.0.50,10.20.0.100,255.255.255.0,1h \
  --dhcp-option=option:router,10.20.0.1 \
  --dhcp-option=option:dns-server,10.20.0.1 \
  --address=/web.lab.local/10.20.0.10 \
  --address=/gw.lab.local/10.20.0.1 \
  --no-resolv \
  --pid-file=/tmp/dnsmasq-gw.pid \
  --dhcp-leasefile=/tmp/dnsmasq-gw.leases \
  --log-facility=/tmp/dnsmasq-gw.log

sudo mkdir -p /etc/netns/client
echo "nameserver 10.20.0.1" | sudo tee /etc/netns/client/resolv.conf >/dev/null

sudo ip netns exec client dhclient -v veth-client

#demo
sudo ip netns exec client ip addr show veth-client
sudo ip netns exec client dig @10.20.0.1 web.lab.local

sudo ip netns exec client ping -c 2 10.20.0.10
sudo ip netns exec client ping -c 2 10.20.0.1

sudo ip netns exec client ping -c 2 web.lab.local
sudo ip netns exec client ping -c 2 gw.lab.local

sudo ip netns exec client curl http://web.lab.local