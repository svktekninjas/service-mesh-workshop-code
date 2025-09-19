#!/bin/bash

echo "=== OpenShift Cluster Validation for Service Mesh ==="
echo ""

# Check OpenShift version
echo "Checking OpenShift version..."
OCP_VERSION=$(oc version -o json | jq -r '.openshiftVersion' 2>/dev/null || oc get clusterversion version -o jsonpath='{.status.desired.version}')
echo "OpenShift version: $OCP_VERSION"

# Validate minimum version (4.10+)
if [[ "$OCP_VERSION" < "4.10" ]]; then
    echo "❌ Error: OpenShift 4.10+ is required for Service Mesh 2.5"
    exit 1
fi

if [[ "$OCP_VERSION" > "4.20" ]]; then
    echo "⚠️  Warning: OpenShift version $OCP_VERSION may not be fully tested with Service Mesh 2.5"
fi

echo "✅ OpenShift version is compatible"
echo ""

# Check cluster resources
echo "Checking cluster resources..."
NODES=$(oc get nodes --no-headers | wc -l)
echo "Number of nodes: $NODES"

if [ "$NODES" -lt 3 ]; then
    echo "⚠️  Warning: Recommended minimum 3 nodes for Service Mesh"
fi

# Check available operators
echo ""
echo "Checking available operators..."
AVAILABLE_OPERATORS=$(oc get packagemanifests -n openshift-marketplace --no-headers | grep -E "(servicemeshoperator|elasticsearch-operator|jaeger-product|kiali-ossm)" | wc -l)
echo "Available Service Mesh operators: $AVAILABLE_OPERATORS/4"

if [ "$AVAILABLE_OPERATORS" -ne 4 ]; then
    echo "❌ Error: Not all required operators are available in the marketplace"
    echo "Missing operators. Please check:"
    echo "  - servicemeshoperator"
    echo "  - elasticsearch-operator" 
    echo "  - jaeger-product"
    echo "  - kiali-ossm"
    exit 1
fi

echo "✅ All required operators are available"
echo ""

# Check user permissions
echo "Checking user permissions..."
USER=$(oc whoami)
echo "Current user: $USER"

# Test cluster-admin permissions
if oc auth can-i create namespaces --quiet; then
    echo "✅ User has cluster-admin permissions"
else
    echo "❌ Error: User lacks cluster-admin permissions required for Service Mesh installation"
    exit 1
fi

echo ""
echo "✅ Cluster validation passed - ready for Service Mesh installation"
