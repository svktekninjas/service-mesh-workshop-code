# Keycloak Route 503 Error - Complete Troubleshooting Guide for Dummies

## Table of Contents
1. [The Problem Summary](#the-problem-summary)
2. [Understanding HTTPS and Routes](#understanding-https-and-routes)
3. [Diagnostic Commands and Analysis](#diagnostic-commands-and-analysis)
4. [Root Cause Identification](#root-cause-identification)
5. [The Solution Explained](#the-solution-explained)
6. [Step-by-Step Fix Implementation](#step-by-step-fix-implementation)
7. [Verification Steps](#verification-steps)
8. [Understanding TLS Termination Types](#understanding-tls-termination-types)
9. [Prevention Tips](#prevention-tips)

---

## The Problem Summary

### What Users See
When accessing Keycloak URL:
```
https://keycloak-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com/auth/
```

Users get:
```
Application is not available
The application is currently not serving requests at this endpoint.
```

Or in curl:
```
HTTP/1.0 503 Service Unavailable
```

### What Should Happen
- Users should see the Keycloak login page
- The authentication flow should work
- HTTPS should be properly handled

### Real-World Analogy
Imagine a secured building with two security checkpoints:
1. **Front Gate (Route)**: Checks your ID and encrypts communication
2. **Building Door (Service)**: Also uses encryption

The problem: The front gate is trying to double-encrypt already encrypted messages, like putting a letter in an envelope, then trying to put that envelope in another envelope that doesn't fit.

---

## Understanding HTTPS and Routes

### Key Concepts Explained

#### 1. **OpenShift Route**
- **What it is**: The public gateway to your application
- **Purpose**: Exposes internal services to the internet
- **Analogy**: Like a receptionist who directs visitors to the right office

#### 2. **TLS/SSL Encryption**
- **What it is**: Secure communication protocol (the 'S' in HTTPS)
- **Purpose**: Encrypts data between browser and server
- **Analogy**: Like speaking in a secret code that only you and the recipient understand

#### 3. **TLS Termination Types**
- **Edge**: Route decrypts traffic, sends plain HTTP to service
- **Passthrough**: Route doesn't touch encryption, passes it directly
- **Re-encrypt**: Route decrypts, then re-encrypts with different certificate

#### 4. **Service Port**
- **What it is**: The door number where the service listens
- **In our case**: Keycloak listens on port 8443 (HTTPS)
- **Problem**: Route might be configured incorrectly for this

---

## Diagnostic Commands and Analysis

### Step 1: Check if Keycloak Pod is Running
```bash
oc get pods -n default | grep keycloak
```
**What I Found**:
```
keycloak-0                             1/1     Running     0       4h26m
keycloak-operator-789f7797dd-vfp5c     1/1     Running     0       5h20m
keycloak-postgresql-7ffbcdd596-dxjfc   1/1     Running     0       4h28m
```
✅ **Analysis**: All pods are running fine

### Step 2: Test Keycloak Internally
```bash
oc exec keycloak-0 -n default -- curl -k -s https://localhost:8443/auth/ -o /dev/null -w "%{http_code}"
```
**Result**: `200`

✅ **Analysis**: Keycloak is working perfectly inside the pod

### Step 3: Check Service Configuration
```bash
oc get svc keycloak -n default -o yaml | grep -A 10 "ports:"
```
**What I Found**:
```yaml
ports:
- name: keycloak
  port: 8443
  protocol: TCP
  targetPort: 8443
```
✅ **Analysis**: Service is correctly configured for HTTPS on port 8443

### Step 4: Test Service from Another Pod
```bash
oc run test-curl --image=curlimages/curl:latest --rm -i --restart=Never -- \
  sh -c "curl -k -s -I https://keycloak.default.svc.cluster.local:8443/auth/ | head -5"
```
**Result**:
```
HTTP/2 200
cache-control: no-cache, must-revalidate, no-transform, no-store
```
✅ **Analysis**: Service works perfectly internally

### Step 5: Check Route Configuration
```bash
oc get route keycloak -n default -o yaml | grep -A 20 "spec:"
```
**What I Found**:
```yaml
spec:
  host: keycloak-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com
  port:
    targetPort: keycloak
  tls:
    termination: reencrypt  # ← PROBLEM HERE!
  to:
    kind: Service
    name: keycloak
```

### Step 6: Test External Route
```bash
curl -k -s -I https://keycloak-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com/auth/
```
**Result**:
```
HTTP/1.0 503 Service Unavailable
```
❌ **Analysis**: Route is not working!

### Step 7: Check Keycloak Logs
```bash
oc logs keycloak-0 -n default --tail=20 | grep -E "(ERROR|WARN|listening|started)"
```
**What I Found**:
```
WFLYSRV0025: Keycloak 19.0.3 started
Http management interface listening on http://0.0.0.0:9990/management
```
**Analysis**: Keycloak started successfully, listening on management port

---

## Root Cause Identification

### The Problem Breakdown

#### What's Happening:
1. **Keycloak Service**: Expects HTTPS traffic on port 8443 ✅
2. **OpenShift Route**: Has `termination: reencrypt` 
3. **Missing Certificates**: Route doesn't have proper certificates for re-encryption
4. **Result**: Route can't establish secure connection to backend

#### Visual Flow:
```
[Browser] --HTTPS--> [Route] --❌ Failed Re-encrypt--> [Service:8443] --> [Keycloak]
                         ↑
                    Problem Here!
                    (No valid certificates)
```

### Why Re-encrypt Fails:
1. **Re-encrypt** means the route will:
   - Decrypt incoming HTTPS traffic
   - Re-encrypt it with a different certificate
   - Send to backend service

2. **Requirements for Re-encrypt**:
   - Route needs the backend service's CA certificate
   - Must trust the backend's certificate
   - Must be able to validate the certificate chain

3. **What's Missing**:
   - Route doesn't have Keycloak's certificate
   - Can't establish trust with the backend
   - Results in 503 error

---

## The Solution Explained

We have three options to fix this:

### Option 1: Use Passthrough (Recommended)
Let Keycloak handle all TLS/SSL directly:
```yaml
tls:
  termination: passthrough
```
**Why this works**: Traffic goes directly to Keycloak without route interference

### Option 2: Use Edge Termination
Terminate TLS at the route, use HTTP internally:
```yaml
tls:
  termination: edge
port:
  targetPort: 8080  # Use HTTP port
```
**Note**: Requires Keycloak to listen on HTTP port

### Option 3: Fix Re-encrypt with Proper Certificates
Provide the route with backend certificates:
```yaml
tls:
  termination: reencrypt
  destinationCACertificate: |
    -----BEGIN CERTIFICATE-----
    [Keycloak's CA certificate]
    -----END CERTIFICATE-----
```

---

## Step-by-Step Fix Implementation

### Solution 1: Passthrough Route (Simplest)

#### Step 1: Delete the Existing Route
```bash
oc delete route keycloak -n default
```

#### Step 2: Create New Passthrough Route
```bash
cat <<EOF | oc apply -f -
apiVersion: route.openshift.io/v1
kind: Route
metadata:
  name: keycloak
  namespace: default
spec:
  host: keycloak-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com
  port:
    targetPort: 8443
  tls:
    termination: passthrough
  to:
    kind: Service
    name: keycloak
    weight: 100
EOF
```

### Solution 2: Edge Termination Route

#### Step 1: Delete Existing Route
```bash
oc delete route keycloak -n default
```

#### Step 2: Create Edge Termination Route
```bash
oc create route edge keycloak \
  --service=keycloak \
  --port=8443 \
  --hostname=keycloak-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com \
  -n default
```

### Solution 3: Fix Re-encrypt Route

#### Step 1: Get Keycloak's Certificate
```bash
# Extract certificate from Keycloak
oc exec keycloak-0 -n default -- \
  openssl s_client -connect localhost:8443 -showcerts </dev/null 2>/dev/null | \
  openssl x509 -outform PEM > keycloak-cert.pem
```

#### Step 2: Create Route with Certificate
```bash
oc create route reencrypt keycloak \
  --service=keycloak \
  --port=8443 \
  --dest-ca-cert=keycloak-cert.pem \
  --hostname=keycloak-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com \
  -n default
```

---

## Verification Steps

### Step 1: Check Route Status
```bash
oc get route keycloak -n default
```
Should show:
```
NAME       HOST/PORT                                            SERVICES   PORT    TERMINATION
keycloak   keycloak-default.apps.[domain]   keycloak   8443    passthrough
```

### Step 2: Test with Curl
```bash
curl -k -I https://keycloak-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com/auth/
```
Should return:
```
HTTP/1.1 200 OK
```

### Step 3: Test Authentication Redirect
```bash
curl -I http://istio-ingressgateway-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com
```
Should redirect to Keycloak login page

### Step 4: Browser Test
1. Open browser
2. Go to: `http://istio-ingressgateway-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com`
3. Should see Keycloak login page
4. No more 503 errors!

---

## Understanding TLS Termination Types

### Visual Comparison

#### Edge Termination
```
[Browser] --HTTPS--> [Route] --HTTP--> [Service] --> [Pod]
           Encrypted    ↑      Unencrypted
                   TLS ends here
```
- **Pros**: Simple, route handles certificates
- **Cons**: Internal traffic unencrypted

#### Passthrough
```
[Browser] --HTTPS--> [Route] --HTTPS--> [Service] --> [Pod]
           Encrypted          Still Encrypted
                   Route just forwards
```
- **Pros**: End-to-end encryption, pod handles certificates
- **Cons**: Can't inspect/modify traffic at route level

#### Re-encrypt
```
[Browser] --HTTPS--> [Route] --HTTPS--> [Service] --> [Pod]
         Encrypted    ↑  ↓    Different encryption
                  Decrypt then
                  Re-encrypt
```
- **Pros**: Can inspect traffic, different internal certificates
- **Cons**: Complex, needs certificate management

---

## Prevention Tips

### 1. Choose the Right Termination Type
- **Use Passthrough** when: Service handles its own TLS (like Keycloak)
- **Use Edge** when: You want simple TLS and internal HTTP is OK
- **Use Re-encrypt** when: You need traffic inspection AND internal encryption

### 2. Always Verify After Creating Routes
```bash
# Quick health check
curl -k -I https://your-route-url/
```

### 3. Document Your TLS Strategy
Create a document specifying:
- Which services use which termination type
- Where certificates are stored
- Who manages certificate renewal

### 4. Use Labels for Clarity
```bash
oc label route keycloak tls-type=passthrough
```

### 5. Monitor Route Health
```bash
# Check route status
oc describe route keycloak | grep -A 5 "Status:"
```

---

## Common Errors and Solutions

| Error | Cause | Solution |
|-------|-------|----------|
| 503 Service Unavailable | Wrong TLS termination | Change to passthrough or edge |
| Connection refused | Wrong port | Check service port configuration |
| Certificate error | Invalid/expired certificate | Update certificates or use passthrough |
| 502 Bad Gateway | Backend not responding | Check pod health and logs |
| Redirect loop | Multiple routes conflicting | Delete duplicate routes |

---

## Quick Command Reference

```bash
# Check Keycloak health
oc get pods -n default | grep keycloak
oc logs keycloak-0 -n default --tail=50

# Test internal connectivity
oc exec keycloak-0 -- curl -k https://localhost:8443/auth/ -o /dev/null -w "%{http_code}"

# Check route configuration
oc get route keycloak -o yaml

# Delete and recreate route (passthrough)
oc delete route keycloak
oc create route passthrough keycloak --service=keycloak --port=8443

# Test the fix
curl -k -I https://keycloak-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com/auth/
```

---

## Summary

### The Problem
- Keycloak route returns 503 error
- Route has `termination: reencrypt` without proper certificates
- Internal service works fine, external access fails

### The Root Cause
- Re-encrypt termination requires certificates that aren't configured
- Route can't establish secure connection to Keycloak backend
- OpenShift returns 503 when backend connection fails

### The Solution
- Change route to use `passthrough` termination
- Let Keycloak handle TLS directly
- Alternative: Use edge termination or provide proper certificates

### Key Takeaway
When a service handles its own TLS (like Keycloak), use passthrough routes to avoid certificate complexity. Only use re-encrypt when you specifically need to inspect or modify traffic at the route level.