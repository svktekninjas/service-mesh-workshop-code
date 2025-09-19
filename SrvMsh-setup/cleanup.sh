#!/bin/bash

echo "=== OpenShift Service Mesh Cleanup ==="
echo ""

# Remove member roll
echo "Removing Service Mesh Member Roll..."
oc delete -k member-roll/ --ignore-not-found=true

# Remove control plane
echo "Removing Service Mesh Control Plane..."
oc delete -k control-plane/ --ignore-not-found=true

# Wait for cleanup
echo "Waiting for resources to be cleaned up..."
sleep 30

# Remove operators (optional - uncomment if needed)
# echo "Removing Service Mesh operators..."
# oc delete -k operators/ --ignore-not-found=true

echo "Cleanup complete!"
