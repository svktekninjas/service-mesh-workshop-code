# Red Hat Service Mesh Certificate Chain Troubleshooting Guide

## Problem Description
Service Mesh ingress/egress gateways fail to communicate with the control plane (istiod) due to certificate validation issues. Gateways show `0/1 Ready` status and logs contain errors about certificate chains and authentication failures.

## Symptoms
- Gateway pods stuck in `0/1 Ready` state
- Error messages in gateway logs:
  ```
  no verified chain is found
  failed to warm certificate
  failed to generate workload certificate
  ```
- Istiod logs showing certificate authentication failures

## Root Cause
Missing or misconfigured certificate chain between gateways and control plane, or incorrect RBAC permissions for service accounts to access certificates.

## Solution Components

### 1. Certificate Chain Setup

#### Create Root CA Certificate
```bash
# Check if istio-ca-secret exists
kubectl get secret istio-ca-secret -n swaroop-dev-istio

# If missing, create the CA certificate secret
kubectl create secret generic istio-ca-secret \
  --from-file=ca-cert.pem \
  --from-file=ca-key.pem \
  --from-file=root-cert.pem \
  --from-file=cert-chain.pem \
  -n swaroop-dev-istio
```

#### Verify Certificate Chain
```bash
# Verify the certificate secret contains all required files
kubectl get secret istio-ca-secret -n swaroop-dev-istio -o jsonpath='{.data}' | jq 'keys'
# Should output: ["ca-cert.pem", "ca-key.pem", "cert-chain.pem", "root-cert.pem"]
```

### 2. Service Account Configuration

#### Gateway Service Accounts
```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: istio-ingressgateway-service-account
  namespace: swaroop-dev-istio
  labels:
    app: istio-ingressgateway
    istio: ingressgateway
---
apiVersion: v1
kind: ServiceAccount
metadata:
  name: istio-egressgateway-service-account
  namespace: swaroop-dev-istio
  labels:
    app: istio-egressgateway
    istio: egressgateway
```

### 3. RBAC Configuration

#### Create Role for Certificate Access
```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: istio-ca-cert-reader
  namespace: swaroop-dev-istio
rules:
- apiGroups: [""]
  resources: ["secrets"]
  resourceNames: ["istio-ca-secret"]
  verbs: ["get", "list", "watch"]
```

#### Create RoleBindings
```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: istio-ingressgateway-ca-cert-reader
  namespace: swaroop-dev-istio
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: istio-ca-cert-reader
subjects:
- kind: ServiceAccount
  name: istio-ingressgateway-service-account
  namespace: swaroop-dev-istio
---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: istio-egressgateway-ca-cert-reader
  namespace: swaroop-dev-istio
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: istio-ca-cert-reader
subjects:
- kind: ServiceAccount
  name: istio-egressgateway-service-account
  namespace: swaroop-dev-istio
```

### 4. ServiceMeshControlPlane Certificate Configuration
```yaml
apiVersion: maistra.io/v2
kind: ServiceMeshControlPlane
metadata:
  name: workshop-install
  namespace: swaroop-dev-istio
spec:
  security:
    certificateAuthority:
      type: Istiod
      istiod:
        type: PrivateKey
        privateKey:
          rootCADir: /etc/cacerts
    controlPlane:
      mtls: true
      cert:
        signer: swaroop-dev-istio/istio-ca-secret
```

## Verification Steps

### 1. Check Service Account Tokens
```bash
# Verify service account has token
kubectl get sa istio-ingressgateway-service-account -n swaroop-dev-istio -o yaml
```

### 2. Verify Certificate Mount in Pods
```bash
# Check ingress gateway pod volumes
kubectl get pod -n swaroop-dev-istio -l app=istio-ingressgateway -o yaml | grep -A5 "volumes:"
```

### 3. Test Certificate Chain
```bash
# Exec into gateway pod and check certificates
kubectl exec -n swaroop-dev-istio deployment/istio-ingressgateway -- ls -la /etc/certs/
```

### 4. Validate RBAC Permissions
```bash
# Test if service account can access the secret
kubectl auth can-i get secret/istio-ca-secret \
  --as=system:serviceaccount:swaroop-dev-istio:istio-ingressgateway-service-account \
  -n swaroop-dev-istio
```

## Troubleshooting Commands

```bash
# Check gateway logs
kubectl logs -n swaroop-dev-istio deployment/istio-ingressgateway --tail=50

# Check istiod logs
kubectl logs -n swaroop-dev-istio deployment/istiod-workshop-install --tail=50 | grep -i cert

# Restart gateways after fixing certificates
kubectl rollout restart deployment/istio-ingressgateway -n swaroop-dev-istio
kubectl rollout restart deployment/istio-egressgateway -n swaroop-dev-istio

# Force recreation if needed
kubectl delete pod -n swaroop-dev-istio -l app=istio-ingressgateway
kubectl delete pod -n swaroop-dev-istio -l app=istio-egressgateway
```

## Prevention
1. Always verify certificate secrets exist before deploying SMCP
2. Ensure service accounts are created with proper labels
3. Configure RBAC before deploying gateways
4. Use cert-manager for automatic certificate rotation
5. Monitor certificate expiration dates

## Related Issues
- Certificate rotation failures
- mTLS configuration conflicts
- Service account token expiration
- Network policies blocking certificate distribution