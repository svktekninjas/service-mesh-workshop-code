#!/bin/bash

echo "Waiting for Service Mesh Control Plane to be ready..."

# Wait for SMCP to be ready
echo "Checking ServiceMeshControlPlane status..."
oc wait --for=condition=Ready smcp/workshop-install -n swaroop-dev-istio --timeout=600s

# Wait for all pods to be running
echo "Waiting for all pods to be running..."
oc wait --for=condition=Ready pods --all -n swaroop-dev-istio --timeout=600s

echo "Service Mesh Control Plane is ready!"
echo ""
echo "Pods in swaroop-dev-istio namespace:"
oc get pods -n swaroop-dev-istio
