# Red Hat Service Mesh Token Authentication Troubleshooting Guide (ROSA/OpenShift)

## Problem Description
Service Mesh gateways fail to authenticate with the control plane (istiod) on ROSA (Red Hat OpenShift Service on AWS) clusters due to token audience mismatch. This issue commonly occurs with Red Hat Service Mesh 2.5+ on managed OpenShift platforms.

## Symptoms
- Gateway pods stuck in `0/1 Ready` state indefinitely
- Continuous authentication errors in logs:
  ```
  rpc error: code = Unauthenticated desc = authentication failure
  token audiences ["https://oidc.op1.openshiftapps.com/..."] is invalid for the target audiences ["istio-ca"]
  ```
- Istiod rejecting gateway connections with JWT validation errors
- Service mesh components unable to establish mTLS communication

## Root Cause
ROSA and managed OpenShift clusters use first-party tokens with OpenShift-specific audiences (OIDC URLs) that don't match the expected `istio-ca` audience. The default `Kubernetes` identity type doesn't handle this token format correctly.

## The Solution: ThirdParty Token Configuration

### Complete SMCP Configuration Fix
```yaml
apiVersion: maistra.io/v2
kind: ServiceMeshControlPlane
metadata:
  name: workshop-install
  namespace: swaroop-dev-istio
spec:
  version: v2.5
  
  # Critical: Required for proper telemetry in v2.5
  telemetry:
    type: Istiod
  
  # Required for proper configuration loading
  general:
    logging:
      componentLevels:
        default: info
    validationMessages: true
  
  # Required profile setting
  profiles:
    - default
  
  proxy:
    logging:
      level: info
  
  tracing:
    type: Jaeger
    sampling: 10000
  
  addons:
    jaeger:
      name: jaeger
      install:
        storage:
          type: Memory
          memory:
            maxTraces: 100000
        ingress:
          enabled: true
    
    kiali:
      enabled: true
      name: kiali
      install:
        dashboard:
          viewOnly: false
        service:
          ingress:
            enabled: true
    
    grafana:
      enabled: true
      install:
        config:
          env:
            GF_SECURITY_ADMIN_USER: admin
            GF_SECURITY_ADMIN_PASSWORD: admin
        service:
          ingress:
            enabled: true
    
    prometheus:
      enabled: true
  
  gateways:
    ingress:
      enabled: true
      namespace: swaroop-dev-istio
      service: {}
      runtime:
        deployment:
          replicas: 1
        container:
          resources:
            requests:
              cpu: 100m
              memory: 128Mi
            limits:
              cpu: 500m
              memory: 512Mi
    egress:
      enabled: true
      namespace: swaroop-dev-istio
      service: {}
      runtime:
        deployment:
          replicas: 1
        container:
          resources:
            requests:
              cpu: 100m
              memory: 128Mi
            limits:
              cpu: 500m
              memory: 512Mi
    openshiftRoute:
      enabled: false
  
  runtime:
    components:
      pilot:
        deployment:
          replicas: 1
        container:
          env:
            # Skip trust domain validation for cross-namespace communication
            PILOT_SKIP_VALIDATE_TRUST_DOMAIN: "true"
            PILOT_ENABLE_WORKLOAD_ENTRY_AUTOREGISTRATION: "true"
          resources:
            requests:
              cpu: 200m
              memory: 256Mi
            limits:
              cpu: 1000m
              memory: 1Gi
      proxy:
        container:
          resources:
            requests:
              cpu: 10m
              memory: 64Mi
            limits:
              cpu: 100m
              memory: 128Mi
  
  # CRITICAL FIX: Use ThirdParty tokens for ROSA/Managed OpenShift
  security:
    dataPlane:
      mtls: false
      automtls: false
    controlPlane:
      mtls: false
    identity:
      type: ThirdParty  # Changed from Kubernetes
      thirdParty:
        audience: istio-ca  # Explicit audience for token validation
```

## Implementation Steps

### 1. Delete Existing Service Mesh Installation
```bash
# Delete the existing SMCP with wrong token configuration
kubectl delete smcp workshop-install -n swaroop-dev-istio

# Wait for all pods to be removed
kubectl get pods -n swaroop-dev-istio --watch
```

### 2. Apply Fixed Configuration
```bash
# Apply the corrected SMCP with ThirdParty token type
kubectl apply -f servicemeshcontrolplane.yaml

# Monitor deployment
kubectl get smcp workshop-install -n swaroop-dev-istio --watch
```

### 3. Verify Gateway Authentication
```bash
# Check gateway pod status (should be 1/1)
kubectl get pods -n swaroop-dev-istio | grep gateway

# Verify no authentication errors in logs
kubectl logs -n swaroop-dev-istio deployment/istio-ingressgateway --tail=20
kubectl logs -n swaroop-dev-istio deployment/istio-egressgateway --tail=20
```

## Key Configuration Elements Explained

### 1. ThirdParty Identity Type
```yaml
identity:
  type: ThirdParty  # Required for ROSA/Managed OpenShift
  thirdParty:
    audience: istio-ca  # Default audience if not specified
```
This tells Service Mesh to use third-party token validation compatible with OpenShift's OIDC tokens.

### 2. Telemetry Configuration
```yaml
telemetry:
  type: Istiod  # Required for v2.5+
```
Critical for proper metrics and telemetry collection in Service Mesh 2.5.

### 3. Trust Domain Validation
```yaml
env:
  PILOT_SKIP_VALIDATE_TRUST_DOMAIN: "true"
```
Allows cross-namespace communication without trust domain conflicts.

## Verification Commands

### Check Token Audience
```bash
# Get the token from a gateway pod
kubectl exec -n swaroop-dev-istio deployment/istio-ingressgateway -- \
  cat /var/run/secrets/kubernetes.io/serviceaccount/token | \
  jwt decode -

# Look for the 'aud' field in the output
```

### Validate Service Mesh Status
```bash
# Check overall SMCP status
kubectl get smcp workshop-install -n swaroop-dev-istio -o yaml | grep -A5 "conditions:"

# Verify all components are ready
kubectl get pods -n swaroop-dev-istio
```

### Test Gateway Connectivity
```bash
# Check if gateways can reach istiod
kubectl exec -n swaroop-dev-istio deployment/istio-ingressgateway -- \
  curl -s istiod-workshop-install.swaroop-dev-istio.svc:15012/debug/endpointz
```

## Common Mistakes to Avoid

1. **Using Kubernetes identity type on ROSA**: Will always fail with token audience mismatch
2. **Missing telemetry configuration**: Causes communication issues in v2.5+
3. **Not deleting SMCP before reapplying**: May not pick up identity type changes
4. **Forgetting gateway namespace specification**: Can cause deployment issues
5. **Enabling mTLS with wrong token type**: Compounds authentication problems

## Platform-Specific Notes

### ROSA (Red Hat OpenShift on AWS)
- Always use `ThirdParty` identity type
- Default OIDC endpoint format: `https://oidc.op1.openshiftapps.com/...`

### ARO (Azure Red Hat OpenShift)
- May also require `ThirdParty` identity type
- Check token audience with `oc get authentication cluster -o yaml`

### Self-Managed OpenShift
- Can typically use `Kubernetes` identity type
- Consider `ThirdParty` if using external OIDC provider

## Rollback Procedure
If issues persist after applying ThirdParty configuration:

```bash
# Delete the SMCP
kubectl delete smcp workshop-install -n swaroop-dev-istio

# For Service Mesh 2.0 compatibility (if 2.5 doesn't work):
# Edit spec.version to v2.0 and reapply
```

## References
- [Red Hat Service Mesh on ROSA Documentation](https://docs.openshift.com/rosa/service_mesh/v2x/installing-ossm.html)
- [Service Mesh Identity Configuration](https://docs.openshift.com/container-platform/4.13/service_mesh/v2x/ossm-security.html)
- Red Hat Support Case Reference: Token audience issues in ROSA clusters