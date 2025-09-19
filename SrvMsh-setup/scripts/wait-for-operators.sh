#!/bin/bash

echo "Waiting for Service Mesh operators to be ready..."

# Wait for Elasticsearch operator
echo "Checking Elasticsearch operator..."
oc wait --for=condition=Ready csv -l operators.coreos.com/elasticsearch-operator.openshift-operators-redhat -n openshift-operators-redhat --timeout=300s

# Wait for Jaeger operator
echo "Checking Jaeger operator..."
oc wait --for=condition=Ready csv -l operators.coreos.com/jaeger-product.openshift-operators -n openshift-operators --timeout=300s

# Wait for Kiali operator
echo "Checking Kiali operator..."
oc wait --for=condition=Ready csv -l operators.coreos.com/kiali-ossm.openshift-operators -n openshift-operators --timeout=300s

# Wait for Service Mesh operator
echo "Checking Service Mesh operator..."
oc wait --for=condition=Ready csv -l operators.coreos.com/servicemeshoperator.openshift-operators -n openshift-operators --timeout=300s

echo "All operators are ready!"
