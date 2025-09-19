# Microservices Deployment Documentation

This documentation covers the complete deployment and testing of the service mesh workshop microservices **without Istio service mesh injection**.

## Documentation Structure

### 📋 [Deployment Guide](./deployment-without-service-mesh.md)
Complete step-by-step deployment instructions for all microservices without service mesh complexity.

**Contents:**
- Environment preparation and cleanup
- MongoDB database deployment and configuration
- Boards service deployment and authentication setup
- App-UI frontend deployment
- Context-scraper utility service deployment
- Troubleshooting common issues

### 🧪 [Testing Procedures](./testing-procedures.md)
Comprehensive testing procedures to verify each component and their integrations.

**Contents:**
- Individual component testing
- Integration testing between services
- Service discovery and network connectivity tests
- Performance and load testing
- Error condition testing
- Automated test scripts

### 🔗 [Service Dependencies](./service-dependencies.md)
Detailed analysis of service dependencies, architecture, and communication patterns.

**Contents:**
- Service dependency graph and relationships
- Network communication patterns
- Configuration dependencies
- Failure impact analysis
- Scaling considerations
- Security and monitoring dependencies

## Quick Start

### Prerequisites
- OpenShift cluster with admin access
- `oc` CLI tool configured
- Service mesh installed (but sidecar injection disabled)

### Deployment Summary
```bash
# 1. Disable service mesh injection
oc annotate namespace default sidecar.istio.io/inject=false --overwrite

# 2. Deploy MongoDB
oc new-app mongo:3.6 --name=boards-mongodb

# 3. Deploy Boards Service
oc new-app -f config/app/boards-fromsource.yaml -p APPLICATION_NAME=boards ...
oc patch dc/boards -p '{"spec":{"template":{"metadata":{"annotations":{"sidecar.istio.io/inject":"false"}}}}}'

# 4. Deploy App-UI
oc new-app -f config/app/app-ui-fromsource.yaml -p APPLICATION_NAME=app-ui ...
oc patch dc/app-ui -p '{"spec":{"template":{"metadata":{"annotations":{"sidecar.istio.io/inject":"false"}}}}}'

# 5. Deploy Context-Scraper
oc new-app -f config/app/context-scraper-fromsource.yaml -p APPLICATION_NAME=context-scraper ...
oc patch dc/context-scraper -p '{"spec":{"template":{"metadata":{"annotations":{"sidecar.istio.io/inject":"false"}}}}}'
```

### Verification
```bash
# Check all services are running
oc get pods
# Expected: All pods show 1/1 Running (no sidecars)

# Test API functionality
oc exec <app-ui-pod> -- curl -s http://boards:8080/api/boards
# Expected: HTTP 200 response with JSON data
```

## Architecture Overview

```
┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│   App-UI    │    │   Boards    │    │Context-     │    │  MongoDB    │
│  (Frontend) │───▶│   (API)     │───▶│Scraper      │    │ (Database)  │
│   Port:8080 │    │  Port:8080  │    │ Port:8080   │    │ Port:27017  │
└─────────────┘    └─────────────┘    └─────────────┘    └─────────────┘
       │                   │                                      ▲
       │                   └──────────────────────────────────────┘
       │                          (Database Connection)
       └─────────────────▶ Keycloak (SSO) - Optional
```

## Key Features Demonstrated

### ✅ Successful Deployments
- **MongoDB**: Database with user authentication
- **Boards Service**: REST API with database connectivity
- **App-UI**: Frontend with authentication flow
- **Context-Scraper**: Utility service

### ✅ Verified Functionality
- Service-to-service communication
- Database connectivity and data persistence
- API endpoint functionality
- Authentication flow initiation
- Service discovery and DNS resolution

### ✅ Testing Coverage
- Individual component health checks
- Integration testing between services
- Database operations (CRUD)
- Network connectivity matrix
- Error condition handling

## Troubleshooting Quick Reference

| Issue | Symptom | Solution |
|-------|---------|----------|
| Sidecar Injection | Pods show `0/2` or `1/2` | Add `sidecar.istio.io/inject=false` annotation |
| MongoDB Auth | `Authentication failed` | Create user with correct credentials |
| DNS Resolution | `ENOTFOUND` errors | Check service endpoints exist |
| Build Failures | Build pods in Error state | Check logs and restart build |

## Next Steps

After successful deployment without service mesh:

1. **Deploy Keycloak** - Complete the authentication flow
2. **Re-enable Service Mesh** - Add Istio sidecars for advanced features
3. **Configure Observability** - Add monitoring, tracing, and metrics
4. **Implement Traffic Management** - Use Istio for advanced routing

## Success Metrics

### Deployment Success Indicators
- ✅ All pods in `1/1 Running` state
- ✅ All services have populated endpoints  
- ✅ API calls return expected HTTP status codes
- ✅ Database operations complete successfully
- ✅ Inter-service communication established
- ✅ No critical errors in application logs

### Performance Benchmarks
- **API Response Time**: < 200ms for simple operations
- **Database Operations**: < 100ms for basic CRUD
- **Service Discovery**: Immediate DNS resolution
- **Pod Startup Time**: < 30 seconds per service

## Contributing

When updating this documentation:

1. **Test all commands** in a clean environment
2. **Update version numbers** and image tags as needed
3. **Verify links** and references between documents
4. **Include troubleshooting** for new issues encountered
5. **Update success criteria** based on current requirements

## Support

For issues with this deployment:

1. Check the [Troubleshooting Guide](./deployment-without-service-mesh.md#troubleshooting-guide)
2. Review [Testing Procedures](./testing-procedures.md) for verification steps
3. Analyze [Service Dependencies](./service-dependencies.md) for architecture questions
4. Check OpenShift cluster logs and events for system-level issues
