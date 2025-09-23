# Keycloak Redirect URL Issue - Complete Troubleshooting Guide

## Table of Contents
1. [Executive Summary](#executive-summary)
2. [The Problem Explained](#the-problem-explained)
3. [Understanding the Architecture](#understanding-the-architecture)
4. [How I Identified the Issue](#how-i-identified-the-issue)
5. [Root Cause Analysis](#root-cause-analysis)
6. [The Fix Strategy](#the-fix-strategy)
7. [Implementation Steps](#implementation-steps)
8. [Service Details and Components](#service-details-and-components)
9. [Verification Process](#verification-process)
10. [Prevention and Best Practices](#prevention-and-best-practices)

---

## Executive Summary

### The Issue
When accessing the application through Istio Gateway, users are redirected to an invalid Keycloak URL:
```
https://0.0.32.251/auth/realms/microservices-demo/protocol/openid-connect/auth...
```
Instead of the proper Keycloak URL:
```
https://keycloak-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com/auth/...
```

### Root Cause
The app-ui application has an environment variable `SSO_SVC_HOST=8443` (just a port number) instead of a proper hostname. The application interprets this number as an IP address in decimal notation.

### The Fix
Update the environment variable to point to the correct Keycloak URL.

---

## The Problem Explained

### What Users Experience
1. User accesses: `http://istio-ingressgateway-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com`
2. App-ui attempts to redirect to Keycloak for authentication
3. Browser shows error: `ERR_ADDRESS_UNREACHABLE`
4. The URL shows: `https://0.0.32.251/auth/...` (invalid IP)

### Why It's Breaking
The number `8443` is being interpreted as an IP address:
- Decimal: 8443
- Hexadecimal: 0x20FB
- IP notation: 0.0.32.251 (0x00.0x00.0x20.0xFB)

### Visual Flow of the Problem
```
[User Browser]
      ↓
[Istio Gateway] ✅ Working (port 8080 fixed)
      ↓
[App-UI Service] ✅ Reachable
      ↓
[App-UI Container]
      ↓
[Reads SSO_SVC_HOST=8443] ❌ Wrong value
      ↓
[Constructs URL: https://8443/auth/...]
      ↓
[Browser interprets as: https://0.0.32.251/auth/...] ❌ Invalid
```

---

## Understanding the Architecture

### Components Involved

#### 1. **Keycloak (Identity Provider)**
- **Purpose**: Provides authentication and authorization
- **Deployment Type**: Keycloak Operator managed
- **Namespace**: default
- **Access Methods**:
  - Internal service: `keycloak.default.svc.cluster.local:8443`
  - External route: `keycloak-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com`

#### 2. **App-UI (Frontend Application)**
- **Purpose**: User interface for the microservices demo
- **Technology**: Node.js Express application
- **Authentication**: Keycloak OpenID Connect
- **Configuration Method**: Environment variables

#### 3. **Istio Service Mesh**
- **Ingress Gateway**: Entry point for external traffic
- **Virtual Service**: Routes traffic to app-ui
- **Purpose**: Traffic management, security, observability

### Authentication Flow (Expected)
```
1. User → Istio Gateway
2. Gateway → App-UI Service
3. App-UI → Check authentication
4. If not authenticated → Redirect to Keycloak
5. Keycloak → User login page
6. User → Enters credentials
7. Keycloak → Redirect back to App-UI with token
8. App-UI → Validate token and serve content
```

---

## How I Identified the Issue

### Step 1: Confirmed Gateway is Working
```bash
curl -I http://istio-ingressgateway-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com
```
**Result**: HTTP 302 redirect (good), but to wrong URL (bad)
```
location: https://8443/auth/realms/microservices-demo/protocol/openid-connect/auth...
```

### Step 2: Checked App-UI Environment Variables
```bash
oc get dc app-ui -n default -o yaml | grep -A 10 "env:"
```
**What I Found**:
```yaml
- name: SSO_SVC_HOST
  value: auth-sso73-x509  # Old value
- name: SSO_SVC_HOST
  value: "8443"          # Duplicate with wrong value!
```

### Step 3: Verified Runtime Environment
```bash
oc exec app-ui-5-t6qjn -c app-ui -n default -- env | grep SSO
```
**Result**:
```
SSO_SVC_HOST=8443
```
This confirmed the app is using just "8443" as the hostname!

### Step 4: Found Available Keycloak Services
```bash
oc get svc -n default | grep keycloak
```
**Result**:
```
keycloak                 ClusterIP  172.30.43.140  <none>  8443/TCP
keycloak-postgresql      ClusterIP  172.30.52.227  <none>  5432/TCP
```

### Step 5: Located Keycloak External Route
```bash
oc get route -n default | grep keycloak
```
**Result**:
```
keycloak  keycloak-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com
```

### Step 6: Checked for Keycloak Configuration File
```bash
oc exec app-ui-5-t6qjn -c app-ui -n default -- cat keycloak.json-example
```
**Found Example Config**:
```json
{
  "realm": "microservices-demo",
  "auth-server-url": "https://keycloak-sso-shared.apps.leonardo.nub3s.io/auth/",
  "resource": "client-app"
}
```

---

## Root Cause Analysis

### The Chain of Events

1. **Original Configuration**: App-UI was configured to use a different SSO service (`auth-sso73-x509`)
2. **Incomplete Update**: Someone tried to update the configuration but only changed the value to "8443" (a port number)
3. **Duplicate Environment Variables**: The DeploymentConfig has duplicate `SSO_SVC_HOST` entries
4. **Last Value Wins**: The second entry (`8443`) overwrites the first
5. **URL Construction Fail**: The app constructs `https://8443/auth/...`
6. **Browser Interpretation**: Browser treats `8443` as decimal IP (0.0.32.251)

### Code Analysis
The app-ui likely has code similar to:
```javascript
const keycloakUrl = `https://${process.env.SSO_SVC_HOST}/auth/realms/...`;
```

With `SSO_SVC_HOST=8443`, this becomes:
```javascript
const keycloakUrl = `https://8443/auth/realms/...`;
```

---

## The Fix Strategy

### Option 1: Use External Keycloak Route (Recommended)
```bash
oc set env dc/app-ui \
  SSO_SVC_HOST=keycloak-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com \
  -n default
```

### Option 2: Use Internal Service Name
```bash
oc set env dc/app-ui \
  SSO_SVC_HOST=keycloak.default.svc.cluster.local:8443 \
  -n default
```

### Option 3: Create Proper Configuration
Create a ConfigMap with all SSO settings:
```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: app-ui-sso-config
  namespace: default
data:
  SSO_HOST: "keycloak-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com"
  SSO_PORT: "443"
  SSO_REALM: "microservices-demo"
  SSO_CLIENT: "client-app"
  SSO_PROTOCOL: "https"
```

---

## Implementation Steps

### Step 1: Backup Current Configuration
```bash
# Save current DC configuration
oc get dc app-ui -n default -o yaml > app-ui-dc-backup.yaml
```

### Step 2: Update the Environment Variable
```bash
# Set the correct Keycloak URL
oc set env dc/app-ui \
  SSO_SVC_HOST=keycloak-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com \
  -n default
```

### Step 3: Trigger Rollout
```bash
# This will create a new deployment with the corrected environment
oc rollout latest dc/app-ui -n default
```

### Step 4: Monitor the Rollout
```bash
# Watch the rollout status
oc rollout status dc/app-ui -n default

# Check new pods are running
oc get pods -n default | grep app-ui
```

### Step 5: Verify Environment in New Pod
```bash
# Get the new pod name
NEW_POD=$(oc get pods -n default -l app=app-ui -o jsonpath='{.items[0].metadata.name}')

# Check the environment
oc exec $NEW_POD -c app-ui -n default -- env | grep SSO
```

---

## Service Details and Components

### Keycloak Services Breakdown

| Service Name | Type | Purpose | Port | Access |
|-------------|------|---------|------|--------|
| keycloak | ClusterIP | Main Keycloak service | 8443 | Internal HTTPS |
| keycloak-discovery | Headless | Service discovery for StatefulSet | 8080 | Internal HTTP |
| keycloak-monitoring | ClusterIP | Metrics and monitoring | 9990 | Internal |
| keycloak-operator-metrics | ClusterIP | Operator metrics | 8383, 8686 | Internal |
| keycloak-postgresql | ClusterIP | Database service | 5432 | Internal |

### Keycloak Routes

| Route Name | URL | Purpose | TLS |
|-----------|-----|---------|-----|
| keycloak | keycloak-default.apps.*.openshiftapps.com | Main access | Re-encrypt |
| keycloak-metrics-rewrite | Same as above | Metrics endpoint | Re-encrypt |

### App-UI Configuration Requirements

| Variable | Required Value | Purpose |
|----------|---------------|---------|
| SSO_SVC_HOST | Keycloak hostname | Where to redirect for auth |
| SSO_SVC_PORT | 443 or 8443 | HTTPS port |
| SSO_REALM | microservices-demo | Keycloak realm |
| SSO_CLIENT_ID | client-app | OAuth client identifier |

### Network Flow Diagram
```
Internet
    ↓
OpenShift Router (Layer 4)
    ↓
Istio Ingress Gateway (Port 8080)
    ↓ [Via Virtual Service]
App-UI Service (Port 8080)
    ↓
App-UI Pod (Port 8080)
    ├── Container: app-ui (main application)
    └── Container: istio-proxy (sidecar)
         ↓ [Redirect for Auth]
    Keycloak Route (HTTPS)
         ↓
    Keycloak Service (Port 8443)
         ↓
    Keycloak Pod
```

---

## Verification Process

### Step 1: Verify Environment Variable
```bash
# Check the DeploymentConfig
oc get dc app-ui -n default -o jsonpath='{.spec.template.spec.containers[0].env[?(@.name=="SSO_SVC_HOST")].value}'

# Should output: keycloak-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com
```

### Step 2: Test Gateway Redirect
```bash
curl -I http://istio-ingressgateway-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com
```
**Expected**: Redirect to proper Keycloak URL

### Step 3: Browser Test
1. Open browser
2. Navigate to gateway URL
3. Should redirect to Keycloak login page
4. URL should show: `https://keycloak-default.apps.*.openshiftapps.com/auth/...`

### Step 4: Complete Authentication Flow
1. Login with test credentials
2. Should redirect back to app-ui
3. Application should be accessible

---

## Prevention and Best Practices

### 1. Use ConfigMaps for Configuration
```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: app-ui-config
data:
  keycloak.json: |
    {
      "realm": "microservices-demo",
      "auth-server-url": "https://keycloak-default.apps.cluster.com/auth/",
      "ssl-required": "external",
      "resource": "client-app",
      "public-client": true
    }
```

### 2. Validate Environment Variables
```bash
# Create a validation script
#!/bin/bash
SSO_HOST=$(oc get dc app-ui -o jsonpath='{.spec.template.spec.containers[0].env[?(@.name=="SSO_SVC_HOST")].value}')
if [[ ! "$SSO_HOST" =~ ^[a-zA-Z] ]]; then
  echo "ERROR: SSO_SVC_HOST must be a hostname, not a number"
  exit 1
fi
```

### 3. Use Service Mesh for Internal Communication
```yaml
apiVersion: networking.istio.io/v1alpha3
kind: ServiceEntry
metadata:
  name: keycloak-internal
spec:
  hosts:
  - keycloak.default.svc.cluster.local
  ports:
  - number: 8443
    name: https
    protocol: HTTPS
  location: MESH_INTERNAL
```

### 4. Document Your Configuration
Always maintain a configuration document:
```markdown
## SSO Configuration
- External URL: keycloak-default.apps.[cluster-domain]
- Internal Service: keycloak.default.svc.cluster.local:8443
- Realm: microservices-demo
- Client ID: client-app
```

### 5. Test Configuration Changes
Before applying to production:
```bash
# Test URL construction
SSO_HOST="your-value-here"
echo "https://${SSO_HOST}/auth/realms/microservices-demo"
# Verify it looks correct
```

---

## Summary

### The Problem
- **What**: App redirects to invalid IP `0.0.32.251` instead of Keycloak
- **Why**: Environment variable `SSO_SVC_HOST=8443` (number instead of hostname)
- **Impact**: Users cannot authenticate or access the application

### The Solution
- **Fix**: Update `SSO_SVC_HOST` to proper Keycloak URL
- **Command**: `oc set env dc/app-ui SSO_SVC_HOST=keycloak-default.apps.[domain]`
- **Result**: Proper authentication flow restored

### Key Lessons
1. Environment variables should be validated before deployment
2. Port numbers (8443) can be misinterpreted as IP addresses
3. Always use fully qualified domain names for external services
4. Test the complete authentication flow after configuration changes

---

## Quick Reference Commands

```bash
# Check current configuration
oc get dc app-ui -o yaml | grep SSO_SVC_HOST

# Update configuration
oc set env dc/app-ui SSO_SVC_HOST=keycloak-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com

# Rollout new version
oc rollout latest dc/app-ui

# Verify the fix
curl -I http://istio-ingressgateway-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com

# Check logs if issues persist
oc logs -f $(oc get pods -l app=app-ui -o name | head -1) -c app-ui
```