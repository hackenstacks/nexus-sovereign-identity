#!/bin/bash

# Start IPFS with clustering
podman run -d \
    --name "nexus-ipfs-head1" \
    --security-opt no-new-privileges \
    -p 5001:5001 \
    -p 8080:8080 \
    -p 4001:4001 \
    -v /home/user/.nexus-security/ipfs:/data/ipfs \
    ipfs/go-ipfs:latest

echo "IPFS head started"
