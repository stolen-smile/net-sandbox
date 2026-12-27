#client (DHCP) <--> sw (br0) <--> gw (LAN + WAN + NAT + dnsmasq) <--> isp (router) <--> web-ext

#!/usr/bin/env bash
set -euo pipefail
#cleaning
sudo pkill dnsmasq 2>/dev/null || true
sudo ip -all netns delete 2>/dev/null || true

#namespaces creation
sudo ip netns add client

sudo ip netns add sw
sudo ip netns exec sw ip link add br0 type bridge

sudo ip netns add gw

sudo ip netns add isp

sudo ip netns add web-ext

#declaring vethes
sudo ip link add veth-client type veth peer name veth-sw-a

sudo ip link add veth-sw-b type veth peer name veth-gw-lan

sudo ip link add veth-gw-wan type veth peer name veth-isp-gw

sudo ip link add veth-isp-web type veth peer name veth-web

#wiring devices

sudo ip link set veth-client netns client

sudo ip link set veth-sw-a netns sw
sudo ip link set veth-sw-b netns sw

sudo ip netns exec sw ip link set veth-sw-a master br0
sudo ip netns exec sw ip link set veth-sw-b master br0

sudo ip link set veth-gw-lan netns gw
sudo ip link set veth-gw-wan netns gw

sudo ip link set veth-isp-gw netns isp
sudo ip link set veth-isp-web netns isp

sudo ip link set veth-web netns web-ext

#up interfaces
sudo ip netns exec client ip link set veth-client up

sudo ip netns exec sw ip link set veth-sw-a up
sudo ip netns exec sw ip link set veth-sw-b up
sudo ip netns exec sw ip link set br0 up

sudo ip netns exec gw ip link set veth-gw-lan up
sudo ip netns exec gw ip link set veth-gw-wan up

sudo ip netns exec isp ip link set veth-isp-gw up
sudo ip netns exec isp ip link set veth-isp-web up

sudo ip netns exec web-ext ip link set veth-web up
 

#lo interfaces up
sudo ip netns exec client ip link set lo up

sudo ip netns exec sw ip link set lo up

sudo ip netns exec gw ip link set lo up

sudo ip netns exec isp ip link set lo up

sudo ip netns exec web-ext ip link set lo up

#adding IPs addresses to devices 

sudo ip netns exec gw ip addr add 10.20.0.1/24 dev veth-gw-lan
sudo ip netns exec gw ip addr add 198.51.100.2/30 dev veth-gw-wan

sudo ip netns exec isp ip addr add 198.51.100.1/30 dev veth-isp-gw

sudo ip netns exec isp ip addr add 203.0.113.1/24 dev veth-isp-web

sudo ip netns exec web-ext ip addr add 203.0.113.10/24 dev veth-web

#routing enable 
sudo ip netns exec isp sysctl -w net.ipv4.ip_forward=1

sudo ip netns exec gw sysctl -w net.ipv4.ip_forward=1

#default gateways

sudo ip netns exec gw ip route add default via 198.51.100.1

sudo ip netns exec web-ext ip route add default via 203.0.113.1

#set up firewall and nat/dnat

sudo ip netns exec gw iptables -P FORWARD DROP

sudo ip netns exec gw iptables -A FORWARD -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT

sudo ip netns exec gw iptables -A FORWARD -d 203.0.113.10 -p tcp --dport 80 -j ACCEPT

sudo ip netns exec gw iptables -A FORWARD -d 203.0.113.10 -p icmp -j ACCEPT

sudo ip netns exec gw iptables -t nat -A POSTROUTING -o veth-gw-wan -j MASQUERADE

sudo ip netns exec gw iptables -t nat -A PREROUTING -i veth-gw-lan -p tcp --dport 8080 -j DNAT --to-destination 203.0.113.10:80

#activating server on web
sudo ip netns exec web-ext python3 -m http.server 80 >/tmp/srv-http.log 2>&1 &

#dhcp

sudo ip netns exec gw dnsmasq \
  --interface=veth-gw-lan \
  --bind-interfaces \
  --dhcp-range=10.20.0.50,10.20.0.100,255.255.255.0,1h \
  --dhcp-option=option:router,10.20.0.1 \
  --dhcp-option=option:dns-server,10.20.0.1 \
  --host-record=web.lab.local,203.0.113.10 \
  --host-record=gw.lab.local,10.20.0.1 \
  --no-resolv \
  --pid-file=/tmp/dnsmasq-gw.pid \
  --dhcp-leasefile=/tmp/dnsmasq-gw.leases \
  --log-facility=/tmp/dnsmasq-gw.log

sudo mkdir -p /etc/netns/client
echo "nameserver 10.20.0.1" | sudo tee /etc/netns/client/resolv.conf >/dev/null

sudo ip netns exec client dhclient -v veth-client