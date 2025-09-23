# HTTPS Enablement Guide for OpenShift Service Mesh (OSSM)

## Overview
This guide demonstrates how to convert an HTTP-based service mesh application to HTTPS with TLS termination at the Istio gateway, covering both application endpoints and Keycloak authentication flows.

## Initial HTTP Setup
Before HTTPS enablement, our setup included:
- App-ui accessible via HTTP through Istio gateway
- Keycloak authentication via HTTP
- Mixed HTTP/HTTPS backend services (Keycloak on HTTPS, app-ui on HTTP)

## Step 1: Understanding the Current Architecture

### Existing Resources
```bash
# List current Istio resources
oc get virtualservice --all-namespaces
oc get gateway --all-namespaces  
oc get destinationrule --all-namespaces
oc get routes --all-namespaces | grep -E "(istio|keycloak|app-ui)"
```

### Current Configuration Analysis
- **Gateway**: HTTP on port 8080
- **VirtualService**: Routes `/auth` to Keycloak (HTTPS backend), `/*` to app-ui (HTTP backend)
- **DestinationRule**: TLS SIMPLE mode for Keycloak backend
- **OpenShift Routes**: HTTP gateway route, separate HTTPS passthrough route

## Step 2: Create Proper TLS Certificate

### Generate Self-Signed Certificate
```bash
# Create certificate with proper SAN for long hostname
openssl req -x509 -newkey rsa:2048 -keyout tls.key -out tls.crt -days 365 -nodes \
  -subj "/CN=istio-gateway" \
  -addext "subjectAltName=DNS:istio-ingressgateway-https-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com,DNS:*.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com"
```

### Update Kubernetes TLS Secrets
```bash
# Update secret in istio namespace (where gateway pod runs)
oc create secret tls istio-ingressgateway-certs --cert=tls.crt --key=tls.key \
  -n swaroop-dev-istio --dry-run=client -o yaml | oc replace -f -

# Update secret in default namespace (where Gateway resource exists)
oc create secret tls istio-ingressgateway-certs --cert=tls.crt --key=tls.key \
  -n default --dry-run=client -o yaml | oc replace -f -

# Store certificates for reference (hidden files)
mv tls.crt .tls.crt && mv tls.key .tls.key
```

## Step 3: Configure Gateway for HTTPS with TLS Termination

### Gateway Configuration
```yaml
apiVersion: networking.istio.io/v1alpha3
kind: Gateway
metadata:
  name: ingressgateway
  namespace: default
spec:
  selector:
    istio: ingressgateway
  servers:
  # HTTP server (optional - for redirects)
  - hosts:
    - '*'
    port:
      name: http
      number: 8080
      protocol: HTTP
  # HTTPS server with TLS termination
  - hosts:
    - '*'
    port:
      name: https
      number: 8443
      protocol: HTTPS
    tls:
      mode: SIMPLE  # TLS termination at gateway
      credentialName: istio-ingressgateway-certs
```

### Apply Gateway Configuration
```bash
oc patch gateway ingressgateway --type='merge' -p='{
  "spec": {
    "servers": [
      {
        "hosts": ["*"],
        "port": {"name": "http", "number": 8080, "protocol": "HTTP"}
      },
      {
        "hosts": ["*"],
        "port": {"name": "https", "number": 8443, "protocol": "HTTPS"},
        "tls": {"mode": "SIMPLE", "credentialName": "istio-ingressgateway-certs"}
      }
    ]
  }
}'
```

## Step 4: VirtualService Configuration

### Existing VirtualService (No Changes Needed)
```yaml
apiVersion: networking.istio.io/v1alpha3
kind: VirtualService
metadata:
  name: ingressgateway
  namespace: default
spec:
  hosts:
  - '*'
  gateways:
  - default/ingressgateway
  http:
  # Route Keycloak authentication requests
  - match:
    - uri:
        prefix: /auth
    route:
    - destination:
        host: keycloak.default.svc.cluster.local
        port:
          number: 8443  # Keycloak HTTPS backend
  # Route all other traffic to app-ui
  - route:
    - destination:
        host: app-ui
        port:
          number: 8080  # app-ui HTTP backend
```

**Note**: VirtualService works for both HTTP and HTTPS traffic from the gateway.

## Step 5: DestinationRule Configuration

### Existing DestinationRule (No Changes Needed)
```yaml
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

## Step 6: Update Application Configuration

### Update SSO Configuration for HTTPS
```bash
# Patch existing deployment to use HTTPS gateway
oc patch dc app-ui -p '{
  "spec": {
    "template": {
      "spec": {
        "containers": [{
          "name": "app-ui",
          "env": [{
            "name": "SSO_SVC_HOST",
            "value": "istio-ingressgateway-https-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com"
          }]
        }]
      }
    }
  }
}'

# Trigger new deployment
oc rollout latest dc/app-ui
oc rollout status dc/app-ui
```

### Update Deployment Templates (Permanent Fix)
```yaml
# config/app/app-ui-fromsource.yaml
- env:
  - name: PROFILE_SVC_HOST
    value: userprofile
  - name: SSO_SVC_HOST
    value: istio-ingressgateway-https-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com
```

## Step 7: OpenShift Route Configuration

### Existing Routes
- **HTTP Route**: `istio-ingressgateway-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com` (port 8080)
- **HTTPS Route**: `istio-ingressgateway-https-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com` (port 8443, passthrough)

### Route Configuration
```bash
# HTTPS route was created earlier
oc get route istio-ingressgateway-https -n swaroop-dev-istio
```

## Step 8: Testing and Validation

### Test HTTPS Connectivity
```bash
# Test app-ui via HTTPS
curl -I -k "https://istio-ingressgateway-https-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com/"

# Expected: HTTP/2 302 redirect to Keycloak

# Test Keycloak via HTTPS  
curl -I -k "https://istio-ingressgateway-https-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com/auth"

# Expected: HTTP/2 303 redirect
```

### Verify TLS Termination
```bash
# Check certificate details
openssl s_client -connect istio-ingressgateway-https-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com:443 -servername istio-ingressgateway-https-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com < /dev/null
```

## Step 9: Browser Access

### Application URL
```
https://istio-ingressgateway-https-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com/
```

**Note**: Browser will show security warning for self-signed certificate. Click "Advanced" → "Proceed to site".

## Architecture Comparison

### Before HTTPS (HTTP Setup)
```
Browser → HTTP Route → Istio Gateway (HTTP:8080) → VirtualService → Services
                                                        ↓
                                              [app-ui:8080, keycloak:8443]
```

### After HTTPS (TLS Termination)
```
Browser → HTTPS Route → Istio Gateway (HTTPS:8443) → TLS Termination → VirtualService → Services
                                                           ↓                    ↓
                                                    [Certificate]      [app-ui:8080, keycloak:8443]
```

## Key Benefits of HTTPS with TLS Termination

1. **Security**: Encrypted traffic from browser to gateway
2. **Observability**: Istio can inspect decrypted traffic for metrics/tracing
3. **Traffic Management**: Apply policies on decrypted traffic
4. **Certificate Management**: Centralized TLS certificate handling
5. **Protocol Support**: HTTP/2 support with TLS termination

## Troubleshooting Common Issues

### Certificate Issues
```bash
# Check certificate in secrets
oc get secret istio-ingressgateway-certs -n swaroop-dev-istio -o yaml
oc get secret istio-ingressgateway-certs -n default -o yaml

# Verify certificate SAN
openssl x509 -in .tls.crt -text -noout | grep -A 1 "Subject Alternative Name"
```

### Gateway Issues
```bash
# Check Gateway status
oc get gateway ingressgateway -o yaml

# Look for validation messages in status section
```

### Route Issues
```bash
# Verify HTTPS route exists
oc get route istio-ingressgateway-https -n swaroop-dev-istio

# Test route connectivity
curl -I -k https://istio-ingressgateway-https-swaroop-dev-istio.apps.o5q3q9s0t8s7g7a.8a9o.p1.openshiftapps.com/
```

## Security Considerations

1. **Production Certificates**: Use proper CA-signed certificates in production
2. **Certificate Rotation**: Implement automated certificate renewal
3. **TLS Versions**: Configure minimum TLS version (1.2+)
4. **Cipher Suites**: Configure strong cipher suites
5. **HSTS Headers**: Enable HTTP Strict Transport Security

## Conclusion

This guide demonstrated successful conversion from HTTP to HTTPS in OpenShift Service Mesh using:
- TLS termination at Istio gateway
- Proper certificate configuration with SAN
- Application configuration updates
- End-to-end HTTPS authentication flow

The result is a secure, encrypted service mesh with centralized TLS management and full observability capabilities.
