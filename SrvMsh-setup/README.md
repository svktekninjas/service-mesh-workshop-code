# OpenShift Service Mesh Setup

This directory contains production-ready infrastructure code to set up OpenShift Service Mesh for the workshop demo, following software development best practices.

## Prerequisites
- **OpenShift 4.19.7** cluster access (validated and optimized)
- `oc` CLI configured and logged in
- Cluster admin privileges
- Minimum 3 worker nodes recommended

## Infrastructure Overview

### Directory Structure
```
SrvMsh-setup/
├── operators/           # Operator subscriptions (Kustomize)
│   ├── elasticsearch-operator.yaml
│   ├── jaeger-operator.yaml
│   ├── kiali-operator.yaml
│   ├── servicemesh-operator.yaml
│   └── kustomization.yaml
├── control-plane/       # Service Mesh Control Plane (Kustomize)
│   ├── namespace.yaml
│   ├── servicemeshcontrolplane.yaml
│   └── kustomization.yaml
├── member-roll/         # Member namespace configuration (Kustomize)
│   ├── servicemeshmemberroll.yaml
│   └── kustomization.yaml
├── scripts/            # Utility scripts
│   ├── wait-for-operators.sh
│   └── wait-for-controlplane.sh
├── install.sh          # Main installation script
├── cleanup.sh          # Cleanup script
└── README.md           # This file
```

### Key Features
- **Kustomize-based**: Organized using Kustomize for maintainable infrastructure code
- **Automated installation**: Single command setup with proper wait conditions
- **Resource optimized**: Configured for demo environment with appropriate limits
- **Complete observability**: Includes Jaeger, Kiali, Grafana, and Prometheus
- **Production patterns**: Follows Red Hat OpenShift Service Mesh best practices

## Installation

### Quick Start (Recommended)
```bash
cd SrvMsh-setup
./install.sh
```

### Validate Cluster First (Optional)
```bash
./scripts/validate-cluster.sh
```

### Manual Step-by-Step
```bash
# 1. Install operators
oc apply -k operators/
./scripts/wait-for-operators.sh

# 2. Create control plane
oc apply -k control-plane/
./scripts/wait-for-controlplane.sh

# 3. Create member roll
oc apply -k member-roll/
```

## Components Installed

### Operators
- **Elasticsearch Operator**: Log storage and indexing
- **Jaeger Operator**: Distributed tracing
- **Kiali Operator**: Service mesh observability
- **Service Mesh Operator**: Core Istio control plane

### Control Plane (`swaroop-dev-istio` namespace)
- **ServiceMeshControlPlane**: `workshop-install` (v2.6)
- **Jaeger**: Memory-based tracing with ingress
- **Kiali**: Service mesh dashboard (admin/admin)
- **Grafana**: Metrics visualization (admin/admin)
- **Prometheus**: Metrics collection
- **Istio Gateways**: Ingress and egress traffic management

### Member Namespaces
- `default`
- `workshop-demo`
- `microservices-demo`

## Expected Final State
After successful installation, verify with:
```bash
oc get pods -n swaroop-dev-istio
```

Expected output:
```
NAME                                      READY   STATUS    RESTARTS   AGE
grafana-xxxxxxxxx-xxxxx                   2/2     Running   0          5h30m
istio-egressgateway-xxxxxxxx-xxxxx        1/1     Running   0          5h30m
istio-ingressgateway-xxxxxxxxx-xxxxx      1/1     Running   0          5h30m
istio-telemetry-xxxxxxxxx-xxxxx           2/2     Running   0          5h25m
istiod-workshop-install-xxxxxxxxx-xxxxx   1/1     Running   0          5m28s
jaeger-xxxxxxxxxx-xxxxx                   2/2     Running   0          5h25m
kiali-xxxxxxxxxx-xxxxx                    1/1     Running   0          5h25m
prometheus-xxxxxxxxx-xxxxx                2/2     Running   0          5h30m
```

## Access Dashboards

### Kiali (Service Mesh Console)
```bash
oc get route kiali -n swaroop-dev-istio
```

### Jaeger (Distributed Tracing)
```bash
oc get route jaeger -n swaroop-dev-istio
```

### Grafana (Metrics Dashboard)
```bash
oc get route grafana -n swaroop-dev-istio
```

## Cleanup
To remove the entire Service Mesh setup:
```bash
./cleanup.sh
```

## Troubleshooting

### Check Operator Status
```bash
oc get csv -n openshift-operators
oc get csv -n openshift-operators-redhat
```

### Check Control Plane Status
```bash
oc get smcp -n swaroop-dev-istio
oc describe smcp workshop-install -n swaroop-dev-istio
```

### Check Member Roll Status
```bash
oc get smmr -n swaroop-dev-istio
oc describe smmr default -n swaroop-dev-istio
```

## OpenShift 4.19.7 Optimizations

This setup has been specifically optimized for OpenShift 4.19.7:

### Version Compatibility
- **Service Mesh**: v2.5 (stable for OCP 4.19.7)
- **Elasticsearch**: 5.8 channel (compatible with OCP 4.19.7)
- **Operators**: Pinned to compatible versions

### Resource Optimization
- **Pilot (istiod)**: 200m CPU, 256Mi memory (increased for stability)
- **Gateways**: 100m CPU, 128Mi memory per gateway
- **Sidecars**: 10m CPU, 64Mi memory (optimized for demo workloads)
- **Jaeger**: Memory storage with 100k trace limit

### Security Enhancements
- **mTLS**: Enabled by default for data plane and control plane
- **Auto-mTLS**: Automatic mutual TLS for service-to-service communication
- **RBAC**: Proper role-based access control

### Validation Features
- Pre-installation cluster validation
- Operator readiness checks
- Control plane health verification
- Resource availability validation

## Architecture Notes
- **Control Plane**: The `istiod-workshop-install` pod handles Traffic Management, Telemetry, and Security
- **Data Plane**: Istio sidecars (envoy proxies) are automatically injected into member namespace pods
- **Gateways**: `istio-ingressgateway` serves as the load balancer for service mesh traffic
- **Observability**: Full stack includes metrics (Prometheus/Grafana), tracing (Jaeger), and topology (Kiali)
