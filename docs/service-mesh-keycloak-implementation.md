# Service Mesh with Keycloak Implementation Guide

## Overview

This implementation guide demonstrates how to integrate Keycloak SSO with a microservices architecture running on OpenShift Service Mesh (Istio). The setup provides secure authentication, authorization, and observability for distributed applications.

## Architecture Components

### Core Services
- **app-ui**: Frontend application (Node.js)
- **boards**: Backend API service
- **context-scraper**: Data processing service
- **userprofile**: User management service
- **Keycloak**: Single Sign-On (SSO) provider
- **PostgreSQL**: Keycloak database

### Service Mesh Components
- **Istio Control Plane**: Traffic management and security
- **Envoy Sidecars**: Service proxy for each pod
- **Kiali**: Service mesh observability
- **Jaeger**: Distributed tracing

## Implementation Steps

### Phase 1: Service Mesh Setup

#### 1.1 Install Service Mesh Operators
```bash
# Install all required operators
oc apply -k SrvMsh-setup/operators/

# Verify operator installation
oc get csv -n openshift-operators | grep -E "(servicemesh|jaeger|kiali|elasticsearch)"
```

#### 1.2 Create Service Mesh Control Plane
```bash
# Deploy Istio control plane
oc apply -f config/istio/servicemesh-controlplane.yaml -n istio-system

# Wait for control plane to be ready
oc get smcp -n istio-system
```

#### 1.3 Configure Service Mesh Member Roll
```bash
# Add namespaces to service mesh
oc apply -f config/istio/servicemesh-memberroll.yaml -n istio-system

# Verify namespace inclusion
oc get smmr -n istio-system
```

### Phase 2: Application Deployment

#### 2.1 Deploy Core Services
```bash
# Deploy all microservices
oc apply -f config/app-ui/ -n default
oc apply -f config/boards/ -n default
oc apply -f config/context-scraper/ -n default
oc apply -f config/userprofile/ -n default

# Verify deployments
oc get pods -n default
```

#### 2.2 Verify Sidecar Injection
```bash
# Check that all pods have 2/2 containers (app + sidecar)
oc get pods -n default -o wide
# Expected: Each pod shows 2/2 in READY column
```

### Phase 3: Keycloak SSO Integration

#### 3.1 Deploy Keycloak Operator
```bash
# Install Keycloak operator
oc apply -f SrvMsh-setup/operators/keycloak-operator.yaml

# Fix PostgreSQL permissions
oc adm policy add-scc-to-user anyuid system:serviceaccount:default:default
oc apply -f config/sso/postgres-deployment-fix.yaml -n default
```

#### 3.2 Deploy Keycloak Instance
```bash
# Deploy Keycloak with service mesh integration
oc apply -f config/sso/sso-keycloak.yaml -n default

# Configure realm and users
oc apply -f config/sso/sso-realm.yaml -n default
oc apply -f config/sso/sso-user1.yaml -n default
oc apply -f config/sso/sso-user2.yaml -n default
```

#### 3.3 Configure Authentication Policies
```bash
# Apply Istio authentication policies
oc apply -f config/istio/request-authentication-boards-jwt.yaml -n default
oc apply -f config/istio/serviceentry-keycloak.yaml -n default
```

### Phase 4: Service Mesh Configuration

#### 4.1 Traffic Management
```bash
# Apply virtual services for routing
oc apply -f config/istio/virtualservice-app-ui.yaml -n default
oc apply -f config/istio/virtualservice-boards.yaml -n default

# Apply destination rules for load balancing
oc apply -f config/istio/destinationrule-boards.yaml -n default
```

#### 4.2 Security Policies
```bash
# Enable mTLS for all services
oc apply -f config/istio/peerauthentication-default.yaml -n default

# Apply authorization policies
oc apply -f config/istio/authorizationpolicy-boards.yaml -n default
```

## Authentication Flow

### 1. User Access Flow
```
User → app-ui → Keycloak (login) → JWT Token → app-ui → boards API
```

### 2. JWT Validation Flow
```
boards API ← Istio Proxy (JWT validation) ← Keycloak (public key)
```

### 3. Service-to-Service Communication
```
app-ui ↔ boards (mTLS) ↔ userprofile (mTLS)
```

## Configuration Details

### App-UI Configuration
```javascript
// Environment variables for Keycloak integration
const SSO_SVC_HOST = process.env.SSO_SVC_HOST || 'keycloak'
const SSO_SVC_PORT = process.env.SSO_SVC_PORT || '8443'

// Keycloak configuration
const authConfig = {
  'realm': 'microservices-demo',
  'auth-server-url': 'https://' + SSO_SVC_HOST + '/auth',
  'ssl-required': 'external',
  'resource': 'client-app',
  'public-client': true,
  'confidential-port': 0
}
```

### Boards API Configuration
```yaml
# JWT authentication policy
apiVersion: security.istio.io/v1beta1
kind: RequestAuthentication
metadata:
  name: boards-jwt
spec:
  selector:
    matchLabels:
      app: boards
  jwtRules:
  - issuer: "https://keycloak:8443/auth/realms/microservices-demo"
    jwksUri: "https://keycloak:8443/auth/realms/microservices-demo/protocol/openid-connect/certs"
```

### Service Mesh Policies
```yaml
# mTLS enforcement
apiVersion: security.istio.io/v1beta1
kind: PeerAuthentication
metadata:
  name: default
spec:
  mtls:
    mode: STRICT
```

## Testing and Validation

### 1. Authentication Testing
```bash
# Test app-ui authentication redirect
APP_UI_ROUTE=$(oc get route app-ui -o jsonpath='{.spec.host}')
curl -I http://$APP_UI_ROUTE
# Expected: 302 redirect to Keycloak
```

### 2. Service Mesh Connectivity
```bash
# Test service-to-service communication
oc exec <app-ui-pod> -c app-ui -- curl -s http://boards:8080/health
# Expected: 200 OK (with mTLS)
```

### 3. JWT Token Validation
```bash
# Test API access with JWT
# 1. Login to get JWT token
# 2. Call boards API with Authorization header
curl -H "Authorization: Bearer <jwt-token>" http://boards:8080/api/boards
```

## Observability

### 1. Kiali Dashboard
```bash
# Access Kiali for service mesh visualization
KIALI_ROUTE=$(oc get route kiali -n istio-system -o jsonpath='{.spec.host}')
echo "Kiali: https://$KIALI_ROUTE"
```

### 2. Jaeger Tracing
```bash
# Access Jaeger for distributed tracing
JAEGER_ROUTE=$(oc get route jaeger -n istio-system -o jsonpath='{.spec.host}')
echo "Jaeger: https://$JAEGER_ROUTE"
```

### 3. Monitoring Metrics
```bash
# Check service mesh metrics
oc exec -n istio-system <istio-proxy-pod> -- curl localhost:15000/stats
```

## Security Features

### 1. Mutual TLS (mTLS)
- Automatic encryption between services
- Certificate management by Istio
- Identity verification for all communication

### 2. JWT Authentication
- Token-based authentication via Keycloak
- Automatic token validation by Istio
- Fine-grained access control

### 3. Authorization Policies
- Role-based access control (RBAC)
- Service-level authorization
- Request-level filtering

## Performance Considerations

### 1. Connection Pooling
```yaml
# Destination rule for connection pooling
apiVersion: networking.istio.io/v1beta1
kind: DestinationRule
metadata:
  name: boards-pool
spec:
  host: boards
  trafficPolicy:
    connectionPool:
      tcp:
        maxConnections: 10
      http:
        http1MaxPendingRequests: 10
        maxRequestsPerConnection: 2
```

### 2. Circuit Breaker
```yaml
# Circuit breaker configuration
spec:
  trafficPolicy:
    outlierDetection:
      consecutiveErrors: 3
      interval: 30s
      baseEjectionTime: 30s
```

## Troubleshooting Guide

### Common Issues

#### 1. Authentication Failures
```bash
# Check Keycloak connectivity
oc exec <app-ui-pod> -- nslookup keycloak

# Verify JWT configuration
oc logs <istio-proxy-container> | grep jwt
```

#### 2. mTLS Issues
```bash
# Check certificate status
istioctl proxy-config secret <pod-name> -n default

# Verify mTLS configuration
istioctl authn tls-check <pod-name>.<namespace>
```

#### 3. Service Discovery Problems
```bash
# Check service registration
oc get svc -n default

# Verify endpoints
oc get endpoints -n default
```

## Best Practices

### 1. Security
- Use strong passwords for Keycloak admin
- Implement proper RBAC policies
- Regular security updates
- Monitor access logs

### 2. Performance
- Configure appropriate resource limits
- Use connection pooling
- Implement circuit breakers
- Monitor latency metrics

### 3. Observability
- Enable distributed tracing
- Set up monitoring dashboards
- Configure alerting rules
- Regular log analysis

## Production Deployment

### 1. High Availability
- Multiple Keycloak instances
- Database clustering
- Load balancer configuration
- Disaster recovery planning

### 2. Scaling
- Horizontal pod autoscaling
- Resource quotas
- Performance testing
- Capacity planning

### 3. Maintenance
- Rolling updates strategy
- Backup procedures
- Monitoring and alerting
- Documentation updates

## Conclusion

This implementation provides a complete microservices architecture with:
- Secure authentication via Keycloak
- Service mesh traffic management
- Comprehensive observability
- Production-ready security policies

The setup demonstrates modern cloud-native patterns for building scalable, secure, and observable distributed applications.
