#!/usr/bin/env bash
set -euo pipefail

# Clean up any previous run
sudo ip netns del pc1 2>/dev/null || true
sudo ip netns del pc2 2>/dev/null || true

#create devices 
sudo ip netns add pc1
sudo ip netns add pc2
sudo ip netns add router1

#create ethernets
sudo ip link add veth-pc1 type veth peer name veth-router1a

sudo ip link add veth-router1b type veth peer name veth-pc2

#connecting virtual cables
sudo ip link set veth-pc1 netns pc1
sudo ip link set veth-router1a netns router1

sudo ip link set veth-router1b netns router1
sudo ip link set veth-pc2 netns pc2

#addresses setup 
sudo ip netns exec pc1 ip addr add 10.0.1.10/24 dev veth-pc1

sudo ip netns exec pc2 ip addr add 10.0.2.10/24 dev veth-pc2

sudo ip netns exec router1 ip addr add 10.0.1.1/24 dev veth-router1a

sudo ip netns exec router1 ip addr add 10.0.2.1/24 dev veth-router1b


#activation of devices
sudo ip netns exec pc1 ip link set veth-pc1 up

sudo ip netns exec pc2 ip link set veth-pc2 up

sudo ip netns exec router1 ip link set veth-router1a up

sudo ip netns exec router1 ip link set veth-router1b up

sudo ip netns exec pc1 ip link set lo up

sudo ip netns exec pc2 ip link set lo up

sudo ip netns exec router1 ip link set lo up

#setup of default gateways
sudo ip netns exec pc1 ip route add default via 10.0.1.1

sudo ip netns exec pc2 ip route add default via 10.0.2.1

#router activation 
sudo ip netns exec router1 sysctl -w net.ipv4.ip_forward=1

#tests

sudo ip netns exec pc1 ping -c 3 10.0.2.10

sudo ip netns exec pc1 ip route

sudo ip netns exec router1 ip neigh

