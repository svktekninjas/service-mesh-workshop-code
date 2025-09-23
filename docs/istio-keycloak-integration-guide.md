# Istio Service Mesh Integration Guide: Adding Keycloak to the Mesh

## Overview
This guide shows how to extend an existing Istio service mesh to include Keycloak SSO and resolve common routing issues.

## Step 1: Understanding the Initial Setup

**Before Integration:**
- App-ui was accessible through Istio gateway
- Keycloak was running separately with its own OpenShift route
- Authentication flow went outside the mesh

**After Integration:**
- Both app-ui and Keycloak route through the same Istio gateway
- Unified entry point for all traffic
- Better observability and traffic management

## Step 2: Creating VirtualService for Keycloak

### 2.1 Check Existing VirtualServices
```bash
oc get virtualservice --all-namespaces
```

### 2.2 Create Consolidated VirtualService
```yaml
# config/istio/virtualservice-consolidated.yaml
apiVersion: networking.istio.io/v1alpha3
kind: VirtualService
metadata:
  name: ingressgateway
  namespace: default
spec:
  hosts:
  - '*'
  gateways:
  - default/ingressgateway  # Important: include namespace
  http:
  # Route Keycloak authentication requests
  - match:
    - uri:
        prefix: /auth
    route:
    - destination:
        host: keycloak.default.svc.cluster.local
        port:
          number: 8443  # Keycloak HTTPS port
  # Route all other traffic to app-ui
  - route:
    - destination:
        host: app-ui
        port:
          number: 8080
```

### 2.3 Apply the Configuration
```bash
oc apply -f config/istio/virtualservice-consolidated.yaml
```

## Step 3: Resolving the 503 Service Unavailable Issue

### 3.1 Common Causes of 503 Errors

**Issue 1: Wrong Port Configuration**
- **Problem**: VirtualService pointing to port 8080, but Keycloak service uses 8443
- **Solution**: Check actual service port and update VirtualService

```bash
# Check Keycloak service ports
oc get svc keycloak -o yaml
```

**Issue 2: TLS Configuration Mismatch**
- **Problem**: Keycloak uses HTTPS but no TLS configuration in Istio
- **Solution**: Create DestinationRule for TLS handling

```yaml
# config/istio/destinationrule-keycloak.yaml
apiVersion: networking.istio.io/v1alpha3
kind: DestinationRule
metadata:
  name: keycloak-dr
  namespace: default
spec:
  host: keycloak.default.svc.cluster.local
  trafficPolicy:
    tls:
      mode: SIMPLE  # For HTTPS backend services
```

**Issue 3: Gateway Reference Error**
- **Problem**: VirtualService references gateway incorrectly
- **Solution**: Use full namespace/name format

```yaml
gateways:
- default/ingressgateway  # Not just "ingressgateway"
```
### 3.2 Troubleshooting Steps

1. **Check VirtualService Status**
```bash
oc get virtualservice ingressgateway -o yaml
# Look for validation messages in status section
```

2. **Verify Service Endpoints**
```bash
oc get endpoints keycloak
oc get endpoints app-ui
```

3. **Check Pod Status**
```bash
oc get pods -l app=keycloak
oc get pods -l app=app-ui
```

4. **Test Individual Services**
```bash
# Test Keycloak directly
oc port-forward svc/keycloak 8443:8443
curl -k https://localhost:8443/auth

# Test app-ui directly
oc port-forward svc/app-ui 8080:8080
curl http://localhost:8080
```

## Step 4: Updating Application Configuration

### 4.1 Update SSO Configuration (Live Patch)
```bash
# Patch existing deployment
oc patch dc app-ui -p '{"spec":{"template":{"spec":{"containers":[{"name":"app-ui","env":[{"name":"SSO_SVC_HOST","value":"istio-ingressgateway-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com"}]}]}}}}'

# Trigger new deployment
oc rollout latest dc/app-ui
```

### 4.2 Update Deployment Templates (Permanent Fix)
```yaml
# config/app/app-ui-fromsource.yaml
- env:
  - name: PROFILE_SVC_HOST
    value: userprofile
  - name: SSO_SVC_HOST
    value: istio-ingressgateway-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com
```

## Step 5: Resolving OpenShift Route vs Istio Gateway Issues

### 5.1 Understanding the Problem
- OpenShift routes and Istio gateways serve different purposes
- Routes expose services externally
- Gateways control traffic within the mesh

### 5.2 HTTP vs HTTPS Routing Issues

**Problem**: Browser redirects HTTP to HTTPS, but Gateway only supports HTTP

**Solution Options:**

**Option A: Use HTTP Only (Recommended for development)**
```bash
# Ensure Gateway supports HTTP
oc get gateway ingressgateway -o yaml
```

**Option B: Add HTTPS Support**
```bash
# Create HTTPS route for Istio gateway
oc create route passthrough istio-ingressgateway-https \
  --service=istio-ingressgateway \
  --port=8443 \
  -n swaroop-dev-istio
```
## Step 6: Testing and Validation

### 6.1 Test Keycloak Through Gateway
```bash
curl -I "http://istio-ingressgateway-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com/auth"
# Should return 303 redirect
```

### 6.2 Test Authentication Flow
```bash
curl -I "http://istio-ingressgateway-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com/"
# Should return 302 redirect to Keycloak
```

### 6.3 Verify Configuration
```bash
# Check VirtualService
oc describe virtualservice ingressgateway

# Check DestinationRule
oc describe destinationrule keycloak-dr

# Check Gateway
oc describe gateway ingressgateway
```

## Common Troubleshooting Commands

### Debug Istio Configuration
```bash
# Check Istio proxy configuration
oc exec -it <app-ui-pod> -c istio-proxy -- pilot-agent request GET config_dump

# Check Envoy clusters
oc exec -it <app-ui-pod> -c istio-proxy -- pilot-agent request GET clusters

# Check Envoy listeners
oc exec -it <app-ui-pod> -c istio-proxy -- pilot-agent request GET listeners
```

### Debug Network Connectivity
```bash
# Test from within mesh
oc exec -it <app-ui-pod> -- curl -I http://keycloak:8443/auth

# Check DNS resolution
oc exec -it <app-ui-pod> -- nslookup keycloak.default.svc.cluster.local
```

## Troubleshooting Checklist

### When Getting 503 Errors:
- [ ] Check service ports match VirtualService destinations
- [ ] Verify DestinationRule TLS configuration for HTTPS services
- [ ] Confirm Gateway reference includes namespace (default/ingressgateway)
- [ ] Validate service endpoints exist and pods are running
- [ ] Test direct service connectivity with port-forward

### When Getting Connection Refused:
- [ ] Verify Istio gateway route exists and is accessible
- [ ] Check if browser is forcing HTTPS redirect
- [ ] Confirm Gateway protocol matches route (HTTP vs HTTPS)
- [ ] Test with curl to isolate browser issues

### When Authentication Fails:
- [ ] Verify SSO_SVC_HOST points to Istio gateway
- [ ] Check Keycloak is accessible through /auth path
- [ ] Confirm redirect URLs use correct gateway hostname
- [ ] Test Keycloak admin console accessibility

## Key Lessons Learned

1. **Always check actual service ports** - Don't assume standard ports
2. **Use full namespace references** in VirtualServices
3. **Handle TLS properly** with DestinationRules
4. **Test incrementally** - Service → VirtualService → Gateway
5. **Browser HTTPS redirects** can mask HTTP connectivity issues
6. **Update both live config and templates** for permanent fixes

## Final Architecture

```
Browser → OpenShift Route → Istio Gateway → VirtualService → Services
                                    ↓
                            [app-ui, keycloak]
```

This setup provides:
- Unified entry point
- Better traffic management
- Enhanced observability
- Consistent security policies
- Simplified routing rules
