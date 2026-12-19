#!/usr/bin/env bash
set -euo pipefail

#clean up
sudo ip -all netns delete

sudo ip netns list

#create devices 
sudo ip netns add pc1
sudo ip netns add pc2
sudo ip netns add sw1
sudo ip netns add sw2
sudo ip netns add sw3

#create ethernets
sudo ip link add veth-pc1 type veth peer name veth-sw1a

sudo ip link add veth-sw2b type veth peer name veth-pc2

sudo ip link add veth-sw1b type veth peer name veth-sw2a

sudo ip link add veth-sw1c type veth peer name veth-sw3a

sudo ip link add veth-sw3b type veth peer name veth-sw2c

#create a bridge interface (br0) inside a sw1
sudo ip  netns exec sw1 ip link add br0 type bridge
sudo ip netns exec sw2 ip link add br1 type bridge
sudo ip netns exec sw3 ip link add br2 type bridge

#connecting virtual cables
sudo ip link set veth-pc1 netns pc1
sudo ip link set veth-pc2 netns pc2

sudo ip link set veth-sw1a netns sw1
sudo ip link set veth-sw1b netns sw1
sudo ip link set veth-sw1c netns sw1

sudo ip link set veth-sw2a netns sw2
sudo ip link set veth-sw2b netns sw2
sudo ip link set veth-sw2c netns sw2

sudo ip link set veth-sw3a netns sw3
sudo ip link set veth-sw3b netns sw3

#plug those ports onto the switch backplane (br0)
sudo ip netns exec sw1 ip link set veth-sw1a master br0
sudo ip netns exec sw1 ip link set veth-sw1b master br0
sudo ip netns exec sw1 ip link set veth-sw1c master br0

sudo ip netns exec sw2 ip link set veth-sw2a master br1
sudo ip netns exec sw2 ip link set veth-sw2b master br1
sudo ip netns exec sw2 ip link set veth-sw2c master br1

sudo ip netns exec sw3 ip link set veth-sw3a master br2
sudo ip netns exec sw3 ip link set veth-sw3b master br2

#addresses setup 
sudo ip netns exec pc1 ip addr add 10.0.1.10/24 dev veth-pc1

sudo ip netns exec pc2 ip addr add 10.0.1.20/24 dev veth-pc2

#activation of devices
sudo ip netns exec pc1 ip link set veth-pc1 up

sudo ip netns exec pc2 ip link set veth-pc2 up

sudo ip netns exec sw1 ip link set veth-sw1a up

sudo ip netns exec sw1 ip link set veth-sw1b up

sudo ip netns exec sw1 ip link set veth-sw1c up

sudo ip netns exec sw2 ip link set veth-sw2a up

sudo ip netns exec sw2 ip link set veth-sw2b up

sudo ip netns exec sw2 ip link set veth-sw2c up

sudo ip netns exec sw3 ip link set veth-sw3a up

sudo ip netns exec sw3 ip link set veth-sw3b up



sudo ip netns exec pc1 ip link set lo up

sudo ip netns exec pc2 ip link set lo up

sudo ip netns exec sw1 ip link set lo up

sudo ip netns exec sw2 ip link set lo up

sudo ip netns exec sw3 ip link set lo up

sudo ip netns exec sw1 ip link set br0 up

sudo ip netns exec sw2 ip link set br1 up

sudo ip netns exec sw3 ip link set br2 up

#demo

sudo ip netns exec sw1 bridge link show

sudo ip netns exec pc1 ping -c 2 10.0.1.20

sudo ip netns exec sw1 ip -s link show veth-sw1b

sleep 2

sudo ip netns exec sw1 ip -s link show veth-sw1b

#enabling stp

sudo ip netns exec sw1 ip link set br0 type bridge stp_state 1
sudo ip netns exec sw2 ip link set br1 type bridge stp_state 1
sudo ip netns exec sw3 ip link set br2 type bridge stp_state 1

sudo ip netns exec sw1 ip -s link show veth-sw1b

