#!/usr/bin/env bash
set -euo pipefail

# Clean up any previous run
sudo ip netns del pc1 2>/dev/null || true
sudo ip netns del pc2 2>/dev/null || true

# Create hosts
sudo ip netns add pc1
sudo ip netns add pc2

# Connect with a veth cable
sudo ip link add veth-pc1 type veth peer name veth-pc2
sudo ip link set veth-pc1 netns pc1
sudo ip link set veth-pc2 netns pc2

# Assign IPs and bring interfaces UP
sudo ip netns exec pc1 ip link set lo up
sudo ip netns exec pc1 ip addr add 10.0.0.1/24 dev veth-pc1
sudo ip netns exec pc1 ip link set veth-pc1 up

sudo ip netns exec pc2 ip link set lo up
sudo ip netns exec pc2 ip addr add 10.0.0.2/24 dev veth-pc2
sudo ip netns exec pc2 ip link set veth-pc2 up

# Verify
sudo ip netns exec pc1 ping -c 3 10.0.0.2
