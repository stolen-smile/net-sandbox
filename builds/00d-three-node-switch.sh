#!/usr/bin/env bash
set -euo pipefail

#clean up
sudo ip -all netns delete

sudo ip netns list

#create devices 
sudo ip netns add pc1
sudo ip netns add pc2
sudo ip netns add sw1


#create ethernets
sudo ip link add veth-pc1 type veth peer name veth-sw1a

sudo ip link add veth-sw1b type veth peer name veth-pc2

#create a bridge interface (br0) inside a sw1
sudo ip  netns exec sw1 ip link add br0 type bridge

#connecting virtual cables
sudo ip link set veth-pc1 netns pc1

sudo ip link set veth-sw1a netns sw1
sudo ip link set veth-sw1b netns sw1

#plug those ports onto the switch backplane (br0)
sudo ip netns exec sw1 ip link set veth-sw1a master br0
sudo ip netns exec sw1 ip link set veth-sw1b master br0

sudo ip link set veth-pc2 netns pc2

#addresses setup 
sudo ip netns exec pc1 ip addr add 10.0.1.10/24 dev veth-pc1

sudo ip netns exec pc2 ip addr add 10.0.1.20/24 dev veth-pc2

#activation of devices
sudo ip netns exec pc1 ip link set veth-pc1 up

sudo ip netns exec pc2 ip link set veth-pc2 up

sudo ip netns exec sw1 ip link set veth-sw1a up

sudo ip netns exec sw1 ip link set veth-sw1b up

sudo ip netns exec sw1 ip link set br0 up

sudo ip netns exec pc1 ip link set lo up

sudo ip netns exec pc2 ip link set lo up

sudo ip netns exec sw1 ip link set lo up

#demo

sudo ip netns exec pc1 ping -c 3 10.0.1.20

sudo ip netns exec pc1 ip -br addr
sudo ip netns exec pc2 ip -br addr

sudo ip netns exec sw1 bridge fdb show br br0

sudo ip netns exec pc1 ping -c 1 10.0.1.20
sudo ip netns exec pc1 ip neigh