# Microservices Deployment Without Service Mesh

## Overview
This document details the step-by-step deployment of the service mesh workshop microservices **without Istio service mesh injection**. This approach ensures applications work correctly before adding service mesh complexity.

## Architecture
```
┌─────────────┐    ┌─────────────┐    ┌─────────────┐    ┌─────────────┐
│   App-UI    │    │   Boards    │    │Context-     │    │  MongoDB    │
│  (Frontend) │───▶│   (API)     │───▶│Scraper      │    │ (Database)  │
│   Port:8080 │    │  Port:8080  │    │ Port:8080   │    │ Port:27017  │
└─────────────┘    └─────────────┘    └─────────────┘    └─────────────┘
       │                   │                                      ▲
       │                   └──────────────────────────────────────┘
       │                          (Database Connection)
       └─────────────────▶ Keycloak (SSO) - Not deployed in this guide
```

## Prerequisites
- OpenShift cluster with admin access
- `oc` CLI tool configured
- Service mesh installed but **sidecar injection disabled**

## Deployment Strategy

### Phase 1: Environment Preparation

#### 1.1 Disable Service Mesh Injection
```bash
# Disable sidecar injection for the entire namespace
oc annotate namespace default sidecar.istio.io/inject=false --overwrite
```

**Why**: Prevents Istio authentication issues that can block application startup.

#### 1.2 Clean Environment
```bash
# Complete cleanup of existing resources
oc delete all --all
oc delete pvc --all
oc delete secret --all
oc delete configmap --all
oc delete dc --all
oc delete bc --all
oc delete is --all
```

### Phase 2: Database Deployment (MongoDB)

#### 2.1 Deploy MongoDB
```bash
# Deploy simple MongoDB without persistence for testing
oc new-app mongo:3.6 --name=boards-mongodb
```

#### 2.2 Verify MongoDB Deployment
```bash
# Check pod status
oc get pods
# Expected: boards-mongodb-xxxxx 1/1 Running

# Check service endpoints
oc get endpoints boards-mongodb
# Expected: boards-mongodb   10.x.x.x:27017
```

#### 2.3 Create Application User
```bash
# Create user for boards application
oc exec boards-mongodb-xxxxx -- mongo boardsDevelopment --eval "
db.createUser({
  user: 'user164',
  pwd: '5gxOnhAx3N6Eyh71',
  roles: [{ role: 'readWrite', db: 'boardsDevelopment' }]
});
"
```

**Dependencies**: None
**Test Result**: ✅ MongoDB running with user authentication

### Phase 3: Boards Service Deployment

#### 3.1 Deploy Boards Application
```bash
cd /path/to/service-mesh-workshop-code
oc new-app -f config/app/boards-fromsource.yaml \
  -p APPLICATION_NAME=boards \
  -p NODEJS_VERSION_TAG=18-ubi8 \
  -p GIT_URI=https://github.com/RedHatGov/service-mesh-workshop-code.git \
  -p GIT_BRANCH=workshop-stable \
  -p DATABASE_SERVICE_NAME=boards-mongodb \
  -p MONGODB_DATABASE=boardsDevelopment
```

#### 3.2 Disable Sidecar Injection for Boards
```bash
# Prevent Istio sidecar injection
oc patch dc/boards -p '{"spec":{"template":{"metadata":{"annotations":{"sidecar.istio.io/inject":"false"}}}}}'
```

#### 3.3 Start Build Process
```bash
oc start-build boards
```

#### 3.4 Verify Boards Deployment
```bash
# Check pod status
oc get pods
# Expected: boards-x-xxxxx 1/1 Running (note: 1/1, not 0/2)

# Check logs for successful startup
oc logs boards-x-xxxxx
# Expected: No MongoDB connection errors
```

**Dependencies**: MongoDB service
**Test Result**: ✅ Boards service connected to MongoDB

### Phase 4: App-UI Deployment

#### 4.1 Deploy App-UI
```bash
oc new-app -f config/app/app-ui-fromsource.yaml \
  -p APPLICATION_NAME=app-ui \
  -p NODEJS_VERSION_TAG=18-ubi8 \
  -p GIT_URI=https://github.com/RedHatGov/service-mesh-workshop-code.git \
  -p GIT_BRANCH=workshop-stable
```

#### 4.2 Disable Sidecar and Build
```bash
oc start-build app-ui
oc patch dc/app-ui -p '{"spec":{"template":{"metadata":{"annotations":{"sidecar.istio.io/inject":"false"}}}}}'
```

#### 4.3 Verify App-UI Deployment
```bash
# Check pod status
oc get pods
# Expected: app-ui-x-xxxxx 1/1 Running

# Test internal connectivity
oc exec app-ui-x-xxxxx -- curl -s -w "Status: %{http_code}\n" http://localhost:8080
# Expected: 302 (redirect to authentication)
```

**Dependencies**: None (standalone frontend)
**Test Result**: ✅ App-UI running and responding

### Phase 5: Context-Scraper Deployment

#### 5.1 Deploy Context-Scraper
```bash
oc new-app -f config/app/context-scraper-fromsource.yaml \
  -p APPLICATION_NAME=context-scraper \
  -p NODEJS_VERSION_TAG=18-ubi8 \
  -p GIT_URI=https://github.com/RedHatGov/service-mesh-workshop-code.git \
  -p GIT_BRANCH=workshop-stable
```

#### 5.2 Disable Sidecar and Build
```bash
oc start-build context-scraper
oc patch dc/context-scraper -p '{"spec":{"template":{"metadata":{"annotations":{"sidecar.istio.io/inject":"false"}}}}}'
```

#### 5.3 Verify Context-Scraper Deployment
```bash
# Check pod status
oc get pods
# Expected: context-scraper-x-xxxxx 1/1 Running
```

**Dependencies**: None (standalone service)
**Test Result**: ✅ Context-scraper running

## Testing and Verification

### Service Connectivity Tests

#### Test 1: Boards API Functionality
```bash
# Test boards API endpoint
oc exec app-ui-x-xxxxx -- curl -s -w "Status: %{http_code}\n" http://boards:8080/api/boards
# Expected: []Status: 200

# Create test data
oc exec app-ui-x-xxxxx -- curl -s -X POST -H "Content-Type: application/json" \
  -d '{"title":"Test Board","description":"Created via API test"}' \
  http://boards:8080/api/boards
# Expected: Created IFslISgKX

# Verify data creation
oc exec app-ui-x-xxxxx -- curl -s http://boards:8080/api/boards
# Expected: JSON array with created board
```

#### Test 2: App-UI Authentication Flow
```bash
# Test app-ui authentication redirect
oc exec boards-x-xxxxx -- curl -s -w "Status: %{http_code}\n" http://app-ui:8080
# Expected: 302 redirect to Keycloak
```

#### Test 3: Database Connectivity
```bash
# Verify MongoDB data persistence
oc exec boards-mongodb-xxxxx -- mongo boardsDevelopment --eval "db.boards.find().pretty()"
# Expected: Shows created board data
```

#### Test 4: Inter-Service Communication
```bash
# Test service-to-service communication
oc exec app-ui-x-xxxxx -- curl -s -w "Status: %{http_code}\n" http://boards:8080/api/boards
oc exec boards-x-xxxxx -- curl -s -w "Status: %{http_code}\n" http://app-ui:8080
# Expected: Both return successful HTTP status codes
```

### Service Endpoints Verification
```bash
# Check all service endpoints are populated
oc get endpoints
# Expected output:
# NAME              ENDPOINTS           AGE
# app-ui            10.x.x.x:8080      Xm
# boards            10.x.x.x:8080      Xm  
# boards-mongodb    10.x.x.x:27017     Xm
# context-scraper   10.x.x.x:8080      Xm
```

## Troubleshooting Guide

### Common Issues and Solutions

#### Issue 1: Sidecar Injection Despite Namespace Annotation
**Symptom**: Pods show `0/2` or `1/2` status instead of `1/1`
**Solution**: 
```bash
oc patch dc/<service-name> -p '{"spec":{"template":{"metadata":{"annotations":{"sidecar.istio.io/inject":"false"}}}}}'
```

#### Issue 2: MongoDB Authentication Failures
**Symptom**: `Authentication failed` in boards service logs
**Solution**: Create the required user in MongoDB:
```bash
oc exec <mongodb-pod> -- mongo boardsDevelopment --eval "
db.createUser({
  user: 'user164',
  pwd: '5gxOnhAx3N6Eyh71', 
  roles: [{ role: 'readWrite', db: 'boardsDevelopment' }]
});"
```

#### Issue 3: DNS Resolution Failures
**Symptom**: `getaddrinfo ENOTFOUND` errors
**Solution**: Verify service endpoints exist:
```bash
oc get endpoints <service-name>
```

#### Issue 4: Build Failures
**Symptom**: Build pods in `Error` or `Failed` state
**Solution**: Check build logs and restart:
```bash
oc logs <build-pod>
oc start-build <service-name>
```

## Final Deployment Status

### Successful Deployment Indicators
- ✅ All pods show `1/1 Running` status (no sidecars)
- ✅ All services have populated endpoints
- ✅ Inter-service communication working
- ✅ Database connectivity established
- ✅ API endpoints responding correctly

### Services Overview
| Service | Pod Status | Endpoint | Port | Dependencies |
|---------|------------|----------|------|--------------|
| MongoDB | 1/1 Running | 10.x.x.x:27017 | 27017 | None |
| Boards | 1/1 Running | 10.x.x.x:8080 | 8080 | MongoDB |
| App-UI | 1/1 Running | 10.x.x.x:8080 | 8080 | None* |
| Context-Scraper | 1/1 Running | 10.x.x.x:8080 | 8080 | None |

*App-UI depends on Keycloak for full functionality, but runs without it

## Next Steps

1. **Deploy Keycloak (SSO)** - Complete authentication flow
2. **Re-enable Service Mesh** - Add Istio sidecars for advanced features
3. **Add Observability** - Configure monitoring, tracing, and metrics
4. **Implement Traffic Management** - Use Istio for canary deployments, circuit breakers

## Key Learnings

1. **Systematic Deployment**: Deploy services one at a time to isolate issues
2. **Database First**: Always deploy and verify database connectivity before dependent services
3. **Disable Service Mesh Initially**: Reduces complexity during initial deployment
4. **Test Each Layer**: Verify each service independently before testing integration
5. **Monitor Pod Status**: `1/1 Running` indicates no sidecar injection
