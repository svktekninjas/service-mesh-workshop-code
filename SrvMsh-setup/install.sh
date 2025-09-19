#!/bin/bash

set -e

echo "=== OpenShift Service Mesh Installation ==="
echo ""

# Validate cluster compatibility
echo "Step 0: Validating cluster compatibility..."
chmod +x scripts/validate-cluster.sh
./scripts/validate-cluster.sh
echo ""

# Check if logged in to OpenShift
if ! oc whoami &> /dev/null; then
    echo "Error: Not logged in to OpenShift. Please run 'oc login' first."
    exit 1
fi

echo "Current user: $(oc whoami)"
echo "Current cluster: $(oc whoami --show-server)"
echo ""

# Install operators
echo "Step 1: Installing Service Mesh operators..."
oc apply -k operators/
echo "Operators installation initiated."
echo ""

# Wait for operators
echo "Step 2: Waiting for operators to be ready..."
chmod +x scripts/wait-for-operators.sh
./scripts/wait-for-operators.sh
echo ""

# Create control plane
echo "Step 3: Creating Service Mesh Control Plane..."
oc apply -k control-plane/
echo "Control Plane creation initiated."
echo ""

# Wait for control plane
echo "Step 4: Waiting for Control Plane to be ready..."
chmod +x scripts/wait-for-controlplane.sh
./scripts/wait-for-controlplane.sh
echo ""

# Create member roll
echo "Step 5: Creating Service Mesh Member Roll..."
oc apply -k member-roll/
echo "Member Roll created."
echo ""

echo "=== Installation Complete ==="
echo ""
echo "Service Mesh is now ready in the 'swaroop-dev-istio' namespace."
echo ""
echo "To verify the installation:"
echo "  oc get pods -n swaroop-dev-istio"
echo ""
echo "To access Kiali dashboard:"
echo "  oc get route kiali -n swaroop-dev-istio"
echo ""
echo "To access Jaeger dashboard:"
echo "  oc get route jaeger -n swaroop-dev-istio"
