# Istio Gateway Routing Issue - Complete Troubleshooting Guide for Dummies

## Table of Contents
1. [The Problem Statement](#the-problem-statement)
2. [Understanding the Architecture](#understanding-the-architecture)
3. [Key Terms Explained](#key-terms-explained)
4. [Step-by-Step Issue Identification](#step-by-step-issue-identification)
5. [Root Cause Analysis](#root-cause-analysis)
6. [The Fix Explained](#the-fix-explained)
7. [Implementation Guide](#implementation-guide)
8. [Verification Steps](#verification-steps)
9. [Lessons Learned](#lessons-learned)

---

## The Problem Statement

### What Users See
When trying to access the application through the Istio Ingress Gateway URL:
```
http://istio-ingressgateway-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com
```

Users get this error:
```
Application is not available
The application is currently not serving requests at this endpoint...
```

### What Should Happen
Users should either:
1. See the application homepage
2. Be redirected to Keycloak for authentication
3. After login, access the application

### Real-World Analogy
Imagine a hotel with a front desk (Istio Gateway) that's supposed to direct guests to their rooms (app-ui service). The front desk exists, the rooms exist, but the front desk is looking at the wrong floor number, so guests can't find their rooms.

---

## Understanding the Architecture

### The Traffic Flow (Simple Version)
```
[Internet Browser] 
        ↓
[OpenShift Route - Port 8080] 
        ↓
[Istio Ingress Gateway Pod]
        ↓
[Istio Gateway Configuration - Port ???]
        ↓
[Virtual Service Routing Rules]
        ↓
[App-UI Service - Port 8080]
        ↓
[App-UI Pod with Sidecar]
```

### What Each Component Does

1. **OpenShift Route**: The public URL that users access
2. **Istio Ingress Gateway Pod**: The actual running gateway that receives traffic
3. **Gateway Configuration**: Rules about which ports to listen on
4. **Virtual Service**: Rules about where to send traffic
5. **App-UI Service**: The Kubernetes service for the application
6. **App-UI Pod**: The actual application container

---

## Key Terms Explained

### 1. **Istio Gateway**
- **What it is**: A configuration that tells Istio which ports to listen on
- **Analogy**: Like a reception desk that needs to know which phone extensions to answer
- **In our case**: Currently listening on wrong port (80 instead of 8080)

### 2. **Virtual Service**
- **What it is**: Routing rules that tell Istio where to send traffic
- **Analogy**: Like a directory that maps room numbers to actual rooms
- **In our case**: Correctly configured to route to app-ui:8080

### 3. **OpenShift Route**
- **What it is**: The public URL that exposes services to the internet
- **Analogy**: Like the hotel's street address
- **In our case**: Forwards traffic to port 8080 of the ingress gateway

### 4. **Service Mesh**
- **What it is**: A layer that manages communication between services
- **Analogy**: Like a postal system within a large company
- **In our case**: Istio managing traffic between all microservices

### 5. **Sidecar Proxy**
- **What it is**: A helper container that runs alongside your application
- **Analogy**: Like a personal assistant for each employee
- **In our case**: The istio-proxy container in the app-ui pod

### 6. **Port Mismatch**
- **What it is**: When different components expect different port numbers
- **Analogy**: Like calling extension 80 when the person is at extension 8080
- **In our case**: Gateway listening on 80, Route sending to 8080

---

## Step-by-Step Issue Identification

### Step 1: Check Pod Status
```bash
oc get pods -n default | grep app-ui
```
**What we found**: 
- Pod is running (2/2 containers - app + sidecar) ✅
- No crashes or restarts ✅

**Why this matters**: Confirms the application itself is healthy

### Step 2: Test Direct Application Access
```bash
curl -I http://app-ui-default.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com
```
**What we found**: 
- Returns 503 Service Unavailable ❌
- Direct route to app has issues

**Why this matters**: Shows routing problem, not application problem

### Step 3: Test Istio Gateway Route
```bash
curl -I http://istio-ingressgateway-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com
```
**What we found**:
- Returns "Application is not available" ❌
- Gateway exists but can't route traffic

**Why this matters**: Confirms the gateway routing is broken

### Step 4: Check Gateway Configuration
```bash
oc get gateway ingressgateway -n default -o yaml
```
**What we found**:
```yaml
port:
  number: 80  # ← PROBLEM HERE!
  name: http
  protocol: HTTP
```

**Why this matters**: Gateway listens on port 80

### Step 5: Check OpenShift Route Target
```bash
oc get route istio-ingressgateway -n swaroop-dev-istio
```
**What we found**:
- Route forwards to port 8080 of the service

**Why this matters**: Route sends traffic to port 8080, not 80

### Step 6: Test Internal Connectivity
```bash
oc exec -n swaroop-dev-istio istio-ingressgateway-xxx -- \
  curl -I http://app-ui.default.svc.cluster.local:8080/
```
**What we found**:
- Returns 302 redirect to Keycloak ✅
- Internal connectivity works perfectly

**Why this matters**: Proves the problem is only with the gateway listener port

---

## Root Cause Analysis

### The Port Mismatch Problem

#### What's Happening:
```
[OpenShift Route] --port 8080--> [Ingress Gateway Pod]
                                           ↓
                                  [Gateway Config listening on port 80]
                                           ↓
                                      ❌ NO LISTENER ON 8080
                                           ↓
                                    "Application not available"
```

#### Why It Fails:
1. **OpenShift Route** sends traffic to port **8080**
2. **Gateway Configuration** only listens on port **80**
3. No listener on 8080 = traffic goes nowhere
4. Result: "Application is not available"

### Visual Comparison:
```
CURRENT (BROKEN):
Route (8080) → Gateway Pod → Gateway Config (80) → ❌ Mismatch!

FIXED:
Route (8080) → Gateway Pod → Gateway Config (8080) → ✅ Match! → App-UI
```

---

## The Fix Explained

### What Needs to Change
Change the Gateway configuration from:
```yaml
port:
  number: 80  # Wrong port
```

To:
```yaml
port:
  number: 8080  # Correct port matching the Route
```

### Why This Fix Works
1. **OpenShift Route** already sends to port 8080
2. **Gateway** will now listen on port 8080
3. **Ports match** = traffic flows correctly
4. **Virtual Service** already configured correctly
5. **App-UI** receives traffic and responds

### The Complete Fixed Configuration
```yaml
apiVersion: networking.istio.io/v1alpha3
kind: Gateway
metadata:
  name: ingressgateway
  namespace: default
spec:
  selector:
    istio: ingressgateway  # Selects the ingress gateway pod
  servers:
  - hosts:
    - '*'  # Accept traffic for any hostname
    port:
      number: 8080  # ← THE FIX: Changed from 80 to 8080
      name: http
      protocol: HTTP
---
apiVersion: networking.istio.io/v1alpha3
kind: VirtualService
metadata:
  name: ingressgateway
  namespace: default
spec:
  hosts:
  - '*'
  gateways:
  - ingressgateway  # Use the gateway above
  http:
  - route:
    - destination:
        host: app-ui  # Send to app-ui service
        port:
          number: 8080
```

---

## Implementation Guide

### Step 1: Save the Fix
Create file: `config/istio/gateway-fixed.yaml`

### Step 2: Apply the Fix
```bash
# Navigate to project directory
cd /Users/swaroop/SIDKS/RH-SrvMsh/service-mesh-workshop-code

# Apply the fixed configuration
oc apply -f config/istio/gateway-fixed.yaml
```

### Step 3: Wait for Propagation
```bash
# Wait 10-30 seconds for Envoy to reload configuration
sleep 15
```

### Step 4: Test the Fix
```bash
# Test with curl
curl -I http://istio-ingressgateway-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com

# Should see: HTTP/1.1 302 Found (redirect to Keycloak)
```

---

## Verification Steps

### 1. Check Gateway is Updated
```bash
oc get gateway ingressgateway -n default -o yaml | grep "number:"
# Should show: number: 8080
```

### 2. Test Browser Access
Open in browser:
```
http://istio-ingressgateway-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com
```
Should redirect to Keycloak login

### 3. Check Envoy Configuration
```bash
oc exec -n swaroop-dev-istio istio-ingressgateway-xxx -- \
  curl -s http://localhost:15000/listeners | grep 8080
# Should show listener on 0.0.0.0:8080
```

### 4. Monitor Traffic Flow
```bash
# Watch logs while accessing the URL
oc logs -f -n swaroop-dev-istio istio-ingressgateway-xxx
# Should see successful HTTP requests
```

---

## Lessons Learned

### Common Pitfalls to Avoid

1. **Always Match Ports**
   - OpenShift Route target port
   - Istio Gateway listener port
   - Must be the same!

2. **Check Multiple Layers**
   - OpenShift routing layer
   - Istio configuration layer
   - Application layer
   - All must align

3. **Don't Assume Defaults**
   - Istio Gateway doesn't default to 8080
   - OpenShift Routes don't default to 80
   - Always verify actual values

### Quick Debugging Checklist
- [ ] Is the pod running?
- [ ] Is the service accessible internally?
- [ ] Does the Gateway port match the Route port?
- [ ] Is the Virtual Service configured?
- [ ] Is the namespace in the Service Mesh Member Roll?
- [ ] Does the pod have a sidecar injected?

---

## Summary

### The Problem
- **Issue**: Port mismatch between OpenShift Route (8080) and Istio Gateway (80)
- **Symptom**: "Application is not available" error
- **Impact**: Users cannot access the application

### The Discovery Process
1. Tested external access - Failed
2. Tested internal access - Worked
3. Compared Route port (8080) vs Gateway port (80)
4. Found the mismatch

### The Solution
- Change Gateway listener port from 80 to 8080
- Single line change in the configuration
- Fixes the entire routing chain

### Key Takeaway
When troubleshooting service mesh issues, always trace the complete path from external route to internal service, checking port configurations at each step.

---

## Additional Resources

- [Istio Gateway Documentation](https://istio.io/latest/docs/reference/config/networking/gateway/)
- [OpenShift Routes Documentation](https://docs.openshift.com/container-platform/latest/networking/routes/route-configuration.html)
- [Service Mesh Troubleshooting](https://docs.openshift.com/container-platform/latest/service_mesh/v2x/ossm-troubleshooting-istio.html)
- [Understanding Istio Traffic Management](https://istio.io/latest/docs/concepts/traffic-management/)