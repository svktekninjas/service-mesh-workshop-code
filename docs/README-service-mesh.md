# Service Mesh Workshop Documentation

This directory contains comprehensive documentation for the Service Mesh Workshop implementation.

## Documentation Index

### 📋 Implementation Guides

- **[Keycloak Operator Guide](keycloak-operator-guide.md)** - Complete guide for installing and configuring Keycloak operator with PostgreSQL fixes
- **[Service Mesh with Keycloak Implementation](service-mesh-keycloak-implementation.md)** - End-to-end implementation guide for service mesh with SSO integration

### 🔧 Technical References

- **[Service Dependencies](service-dependencies.md)** - Service interaction diagrams and dependency mapping
- **[Testing Procedures](testing-procedures.md)** - Comprehensive testing procedures for all components
- **[Deployment without Service Mesh](deployment-without-service-mesh.md)** - Alternative deployment approach

## Quick Start

### Prerequisites
- OpenShift cluster with admin access
- Service mesh operators installed
- Target namespace configured

### Installation Order
1. **Service Mesh Setup** - Install operators and control plane
2. **Application Deployment** - Deploy microservices with sidecar injection
3. **Keycloak Integration** - Install operator and configure SSO
4. **Security Policies** - Apply authentication and authorization rules

### Key Components
- **app-ui**: Frontend application with Keycloak integration
- **boards**: Backend API with JWT validation
- **context-scraper**: Data processing service
- **userprofile**: User management service
- **Keycloak**: SSO provider with PostgreSQL backend

## Architecture Overview

```
┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│   app-ui    │    │   boards    │    │ userprofile │
│ + sidecar   │◄──►│ + sidecar   │◄──►│ + sidecar   │
└─────────────┘    └─────────────┘    └─────────────┘
       │                  │                  │
       └──────────────────┼──────────────────┘
                          │
              ┌─────────────────┐
              │    Keycloak     │
              │   (SSO/Auth)    │
              │   + sidecar     │
              └─────────────────┘
                          │
              ┌─────────────────┐
              │   PostgreSQL    │
              │   (Database)    │
              │   + sidecar     │
              └─────────────────┘
```

## Service Mesh Features

### 🔐 Security
- **mTLS**: Automatic mutual TLS between all services
- **JWT Authentication**: Token-based authentication via Keycloak
- **Authorization Policies**: Fine-grained access control
- **Security Context Constraints**: Proper OpenShift security configuration

### 🚦 Traffic Management
- **Load Balancing**: Intelligent traffic distribution
- **Circuit Breakers**: Fault tolerance and resilience
- **Retries**: Automatic retry policies
- **Timeouts**: Request timeout configuration

### 📊 Observability
- **Distributed Tracing**: End-to-end request tracing with Jaeger
- **Metrics Collection**: Prometheus metrics for all services
- **Service Graph**: Visual service topology with Kiali
- **Access Logs**: Comprehensive logging for debugging

## Common Issues and Solutions

### Keycloak PostgreSQL Permissions
**Issue**: `Permission denied` errors in PostgreSQL container
**Solution**: Apply `anyuid` SCC and PostgreSQL deployment fix
```bash
oc adm policy add-scc-to-user anyuid system:serviceaccount:default:default
oc apply -f config/sso/postgres-deployment-fix.yaml -n default
```

### Service Mesh Sidecar Injection
**Issue**: Pods not getting Istio sidecars
**Solution**: Verify namespace is in ServiceMeshMemberRoll and has injection annotation
```bash
oc label namespace default istio-injection=enabled
```

### Authentication Redirect Issues
**Issue**: app-ui not redirecting to Keycloak
**Solution**: Verify Keycloak service discovery and environment variables
```bash
oc get svc keycloak -n default
oc env deployment/app-ui --list | grep SSO
```

## Testing Procedures

### 1. Service Mesh Connectivity
```bash
# Test service-to-service communication
oc exec <app-ui-pod> -c app-ui -- curl -s http://boards:8080/health
```

### 2. Authentication Flow
```bash
# Test authentication redirect
APP_UI_ROUTE=$(oc get route app-ui -o jsonpath='{.spec.host}')
curl -I http://$APP_UI_ROUTE
```

### 3. JWT Token Validation
```bash
# Test API access with JWT token
curl -H "Authorization: Bearer <jwt-token>" http://boards:8080/api/boards
```

## Monitoring and Observability

### Kiali Dashboard
- Service topology visualization
- Traffic flow analysis
- Configuration validation
- Security policy overview

### Jaeger Tracing
- Distributed request tracing
- Performance analysis
- Error tracking
- Service dependency mapping

### Prometheus Metrics
- Service performance metrics
- Resource utilization
- Custom application metrics
- Alerting rules

## Production Considerations

### High Availability
- Multiple Keycloak instances
- Database clustering
- Load balancer configuration
- Disaster recovery planning

### Security Hardening
- Strong password policies
- Certificate management
- Network policies
- Regular security updates

### Performance Optimization
- Resource limits and requests
- Connection pooling
- Circuit breaker configuration
- Caching strategies

## Contributing

When adding new documentation:
1. Follow the existing structure and format
2. Include practical examples and code snippets
3. Add troubleshooting sections for common issues
4. Update this index with new documentation links

## Support

For issues and questions:
1. Check the troubleshooting sections in each guide
2. Review OpenShift and Istio documentation
3. Consult the service mesh community resources
4. File issues in the project repository
