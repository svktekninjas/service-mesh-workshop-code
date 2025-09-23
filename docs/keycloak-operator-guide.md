# Keycloak Operator Installation and Deployment Guide

## Overview

This guide provides step-by-step instructions for installing the Keycloak operator and deploying Keycloak instances in OpenShift with service mesh integration.

## Prerequisites

- OpenShift cluster with admin access
- `oc` CLI tool configured
- Service mesh (Istio) installed and configured
- Target namespace with sidecar injection enabled

## Architecture

```
┌─────────────────┐    ┌─────────────────┐    ┌─────────────────┐
│   Keycloak      │    │   PostgreSQL    │    │   App Services  │
│   (SSO Server)  │◄──►│   (Database)    │    │   (app-ui, etc) │
│   + Istio Proxy │    │   + Istio Proxy │    │   + Istio Proxy │
└─────────────────┘    └─────────────────┘    └─────────────────┘
         │                       │                       │
         └───────────────────────┼───────────────────────┘
                                 │
                    ┌─────────────────┐
                    │ Service Mesh    │
                    │ (Istio)         │
                    └─────────────────┘
```

## Step 1: Install Keycloak Operator

### 1.1 Create Operator Configuration

Create the operator installation file:

```bash
# File: SrvMsh-setup/operators/keycloak-operator.yaml
---
apiVersion: operators.coreos.com/v1
kind: OperatorGroup
metadata:
  name: keycloak-operator-group
  namespace: default
spec:
  targetNamespaces:
  - default
---
apiVersion: operators.coreos.com/v1alpha1
kind: Subscription
metadata:
  name: keycloak-operator
  namespace: default
spec:
  channel: alpha
  installPlanApproval: Automatic
  name: keycloak-operator
  source: community-operators
  sourceNamespace: openshift-marketplace
```

### 1.2 Install the Operator

```bash
# Apply the operator configuration
oc apply -f SrvMsh-setup/operators/keycloak-operator.yaml

# Verify operator installation
oc get csv -n default | grep keycloak
# Expected output: keycloak-operator.v19.0.3 ... Succeeded

# Check operator pod
oc get pods -n default | grep keycloak-operator
# Expected output: keycloak-operator-xxx 1/1 Running
```

### 1.3 Verify CRDs Installation

```bash
# Check if Keycloak Custom Resource Definitions are installed
oc get crd | grep keycloak
# Expected output:
# keycloakbackups.keycloak.org
# keycloakclients.keycloak.org
# keycloakrealms.keycloak.org
# keycloaks.keycloak.org
# keycloakusers.keycloak.org
```

## Step 2: Fix PostgreSQL Permissions

### 2.1 Apply Security Context Constraint

The Keycloak operator creates a PostgreSQL database that requires special permissions in OpenShift:

```bash
# Apply anyuid SCC to allow PostgreSQL to run with required user ID
oc adm policy add-scc-to-user anyuid system:serviceaccount:default:default
```

### 2.2 Apply PostgreSQL Fix

```bash
# Apply the PostgreSQL deployment fix (resolves permission issues)
oc apply -f config/sso/postgres-deployment-fix.yaml -n default
```

## Step 3: Deploy Keycloak Instance

### 3.1 Create Keycloak Configuration

```yaml
# File: config/sso/sso-keycloak.yaml
apiVersion: keycloak.org/v1alpha1
kind: Keycloak
metadata:
  name: workshop-keycloak
  labels:
    app: sso
  annotations:
    sidecar.istio.io/inject: "true"  # Enable service mesh integration
spec:
  externalAccess:
    enabled: true  # Create OpenShift route for external access
  instances: 1     # Single instance deployment
```

### 3.2 Deploy Keycloak

```bash
# Deploy Keycloak instance
oc apply -f config/sso/sso-keycloak.yaml -n default

# Monitor deployment progress
oc get pods -n default | grep keycloak
# Expected output:
# keycloak-0                    1/1 Running
# keycloak-postgresql-xxx       1/1 Running
# keycloak-operator-xxx         1/1 Running
```

### 3.3 Verify Services

```bash
# Check Keycloak services
oc get svc -n default | grep keycloak
# Expected output:
# keycloak                    ClusterIP   xxx   8443/TCP
# keycloak-discovery          ClusterIP   None  8080/TCP
# keycloak-monitoring         ClusterIP   xxx   9990/TCP
# keycloak-postgresql         ClusterIP   xxx   5432/TCP
```

## Step 4: Configure External Access

### 4.1 Get Keycloak Route

```bash
# Get the external route URL
oc get route -n default | grep keycloak
# Note the HOST/PORT column for external access
```

### 4.2 Access Keycloak Admin Console

```bash
# Get admin credentials
oc get secret credential-workshop-keycloak -n default -o jsonpath='{.data.ADMIN_PASSWORD}' | base64 -d
```

Access Keycloak at: `https://<route-url>/auth/admin`
- Username: `admin`
- Password: `<decoded-password>`

## Step 5: Configure Realm and Clients

### 5.1 Deploy Realm Configuration

```bash
# Apply realm configuration for microservices
oc apply -f config/sso/sso-realm.yaml -n default

# Apply user configurations
oc apply -f config/sso/sso-user1.yaml -n default
oc apply -f config/sso/sso-user2.yaml -n default
```

### 5.2 Verify Realm Creation

```bash
# Check KeycloakRealm resources
oc get keycloakrealms -n default
# Expected output: microservices-demo-keycloakrealm

# Check KeycloakUser resources
oc get keycloakusers -n default
# Expected output: user1, user2
```

## Step 6: Service Mesh Integration

### 6.1 Verify Sidecar Injection

```bash
# Check that Keycloak pods have sidecars (2/2 containers)
oc get pods -n default | grep keycloak
# Expected: keycloak-0 2/2 Running (keycloak + istio-proxy)
```

### 6.2 Configure Service Mesh Policies

```bash
# Apply Istio configurations for Keycloak
oc apply -f config/istio/serviceentry-keycloak.yaml -n default
oc apply -f config/istio/request-authentication-boards-jwt.yaml -n default
```

## Step 7: Application Integration

### 7.1 Update Application Configuration

Ensure your applications (app-ui, etc.) are configured to use Keycloak:

```bash
# Check app-ui environment variables
oc get pod app-ui-xxx -o jsonpath='{.spec.containers[0].env[*]}' | jq .
# Should include: SSO_SVC_HOST pointing to Keycloak service
```

### 7.2 Test Authentication Flow

```bash
# Test app-ui authentication redirect
oc exec <app-ui-pod> -- curl -s -w "Status: %{http_code}\n" http://app-ui:8080
# Expected: 302 redirect to Keycloak
```

## Troubleshooting

### Common Issues

#### 1. PostgreSQL Permission Denied
**Error:** `mkdir: cannot create directory '/var/lib/pgsql/data/userdata': Permission denied`

**Solution:**
```bash
# Apply anyuid SCC
oc adm policy add-scc-to-user anyuid system:serviceaccount:default:default

# Apply PostgreSQL fix
oc apply -f config/sso/postgres-deployment-fix.yaml -n default

# Restart PostgreSQL pod
oc delete pod <postgresql-pod-name> -n default
```

#### 2. Operator Installation Failed
**Error:** `UnsupportedOperatorGroup` or `MultiNamespace not supported`

**Solution:**
```bash
# Ensure OperatorGroup targets single namespace
spec:
  targetNamespaces:
  - default  # Only one namespace
```

#### 3. Keycloak Pod CrashLoopBackOff
**Error:** Database connection issues

**Solution:**
```bash
# Check PostgreSQL is running
oc get pods | grep postgresql

# Check Keycloak logs
oc logs keycloak-0 -n default

# Restart Keycloak pod
oc delete pod keycloak-0 -n default
```

### Verification Commands

```bash
# Check all Keycloak resources
oc get keycloak,keycloakrealm,keycloakuser -n default

# Check pod status with sidecars
oc get pods -n default -o wide | grep keycloak

# Check services and routes
oc get svc,route -n default | grep keycloak

# Check operator logs
oc logs deployment/keycloak-operator -n default
```

## Security Considerations

1. **Change Default Passwords:** Always change default admin passwords in production
2. **TLS Configuration:** Ensure proper TLS certificates for production deployments
3. **Network Policies:** Implement network policies to restrict access
4. **RBAC:** Configure proper role-based access control
5. **Secrets Management:** Use OpenShift secrets for sensitive configuration

## Production Recommendations

1. **High Availability:** Deploy multiple Keycloak instances
2. **External Database:** Use managed PostgreSQL service
3. **Backup Strategy:** Implement regular database backups
4. **Monitoring:** Set up monitoring and alerting
5. **Resource Limits:** Configure appropriate CPU/memory limits

## Integration with Service Mesh

### Benefits
- **mTLS:** Automatic mutual TLS between services
- **Traffic Management:** Load balancing and circuit breaking
- **Observability:** Distributed tracing and metrics
- **Security:** Fine-grained access control policies

### Configuration
- Sidecar injection enabled via annotation
- Service entries for external access
- Authentication policies for JWT validation
- Authorization policies for access control

## Conclusion

This guide provides a complete setup for Keycloak operator deployment with service mesh integration. The configuration enables secure authentication for microservices while leveraging Istio's traffic management and security features.

For additional configuration options, refer to the [Keycloak Operator Documentation](https://github.com/keycloak/keycloak-operator).
