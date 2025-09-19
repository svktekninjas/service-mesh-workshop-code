# Testing Procedures for Microservices Deployment

## Overview
This document provides detailed testing procedures to verify each component and their dependencies in the microservices architecture.

## Testing Strategy

### 1. Component-Level Testing
Test each service individually to ensure basic functionality.

### 2. Integration Testing  
Test service-to-service communication and data flow.

### 3. End-to-End Testing
Test complete user workflows across all services.

## Individual Component Tests

### MongoDB Database Testing

#### Test 1: Basic Connectivity
```bash
# Test MongoDB is running and accepting connections
oc exec <mongodb-pod> -- mongo --eval "db.adminCommand('ping')"
# Expected: { "ok" : 1 }
```

#### Test 2: User Authentication
```bash
# Test user can authenticate
oc exec <mongodb-pod> -- mongo -u user164 -p 5gxOnhAx3N6Eyh71 boardsDevelopment --eval "db.runCommand({connectionStatus : 1})"
# Expected: Authentication successful
```

#### Test 3: Database Operations
```bash
# Test CRUD operations
oc exec <mongodb-pod> -- mongo -u user164 -p 5gxOnhAx3N6Eyh71 boardsDevelopment --eval "
db.test.insertOne({test: 'data'});
db.test.findOne();
db.test.deleteOne({test: 'data'});
"
# Expected: Insert, find, and delete operations succeed
```

### Boards Service Testing

#### Test 1: Health Check
```bash
# Test service is responding
oc exec <any-pod> -- curl -s -w "Status: %{http_code}\n" http://boards:8080/api/boards
# Expected: Status: 200
```

#### Test 2: Create Board
```bash
# Test POST endpoint
oc exec <any-pod> -- curl -s -X POST -H "Content-Type: application/json" \
  -d '{"title":"Test Board","description":"API Test"}' \
  http://boards:8080/api/boards
# Expected: Returns board ID (e.g., "Created IFslISgKX")
```

#### Test 3: Retrieve Boards
```bash
# Test GET endpoint
oc exec <any-pod> -- curl -s http://boards:8080/api/boards | jq .
# Expected: JSON array with board objects
```

#### Test 4: Database Integration
```bash
# Verify data persists in MongoDB
oc exec <mongodb-pod> -- mongo -u user164 -p 5gxOnhAx3N6Eyh71 boardsDevelopment --eval "db.boards.find().pretty()"
# Expected: Shows boards created via API
```

### App-UI Service Testing

#### Test 1: Service Response
```bash
# Test app-ui responds
oc exec <any-pod> -- curl -s -w "Status: %{http_code}\n" http://app-ui:8080
# Expected: Status: 302 (redirect to auth)
```

#### Test 2: Static Assets
```bash
# Test static file serving
oc exec <any-pod> -- curl -s -w "Status: %{http_code}\n" http://app-ui:8080/favicon.ico
# Expected: Status: 200 or 404 (but not 5xx)
```

#### Test 3: Authentication Flow
```bash
# Test authentication redirect
oc exec <any-pod> -- curl -s http://app-ui:8080 | grep -o "https://.*auth.*"
# Expected: Keycloak authentication URL
```

### Context-Scraper Service Testing

#### Test 1: Service Availability
```bash
# Test service is running
oc exec <any-pod> -- curl -s -w "Status: %{http_code}\n" http://context-scraper:8080/
# Expected: Status: 404 or 200 (service responding)
```

#### Test 2: API Endpoints
```bash
# Test various endpoints
oc exec <any-pod> -- curl -s -w "Status: %{http_code}\n" http://context-scraper:8080/api
oc exec <any-pod> -- curl -s -w "Status: %{http_code}\n" http://context-scraper:8080/health
# Expected: Service responds (may be 404 if endpoint doesn't exist)
```

## Integration Testing

### Service-to-Service Communication

#### Test 1: App-UI to Boards
```bash
# Test app-ui can reach boards service
oc exec <app-ui-pod> -- curl -s -w "Status: %{http_code}\n" http://boards:8080/api/boards
# Expected: Status: 200
```

#### Test 2: Boards to MongoDB
```bash
# Test boards service database connectivity
oc logs <boards-pod> | grep -i "mongo\|database\|connection"
# Expected: No connection errors
```

#### Test 3: Cross-Service Data Flow
```bash
# Create board via app-ui context, verify in database
oc exec <app-ui-pod> -- curl -s -X POST -H "Content-Type: application/json" \
  -d '{"title":"Integration Test","description":"Cross-service test"}' \
  http://boards:8080/api/boards

# Verify in database
oc exec <mongodb-pod> -- mongo -u user164 -p 5gxOnhAx3N6Eyh71 boardsDevelopment --eval "db.boards.find({title: 'Integration Test'}).pretty()"
# Expected: Board appears in database
```

### Network Connectivity Matrix

| From Service | To Service | Test Command | Expected Result |
|--------------|------------|--------------|-----------------|
| App-UI | Boards | `curl http://boards:8080/api/boards` | 200 OK |
| App-UI | Context-Scraper | `curl http://context-scraper:8080/` | 404/200 |
| Boards | MongoDB | Connection in logs | No errors |
| Any Pod | App-UI | `curl http://app-ui:8080` | 302 Redirect |

## Service Discovery Testing

### DNS Resolution Tests
```bash
# Test internal DNS resolution
oc exec <any-pod> -- nslookup boards
oc exec <any-pod> -- nslookup app-ui  
oc exec <any-pod> -- nslookup context-scraper
oc exec <any-pod> -- nslookup boards-mongodb
# Expected: All resolve to cluster IPs
```

### Service Endpoint Tests
```bash
# Verify service endpoints are populated
oc get endpoints
# Expected: All services have IP:PORT endpoints

# Test specific service endpoints
oc describe endpoints boards
oc describe endpoints app-ui
oc describe endpoints context-scraper
oc describe endpoints boards-mongodb
# Expected: Each shows target pod IP and port
```

## Performance and Load Testing

### Basic Load Test
```bash
# Simple load test on boards API
for i in {1..10}; do
  oc exec <app-ui-pod> -- curl -s -w "Time: %{time_total}s Status: %{http_code}\n" http://boards:8080/api/boards &
done
wait
# Expected: All requests complete successfully
```

### Concurrent Operations Test
```bash
# Test concurrent board creation
for i in {1..5}; do
  oc exec <app-ui-pod> -- curl -s -X POST -H "Content-Type: application/json" \
    -d "{\"title\":\"Load Test $i\",\"description\":\"Concurrent test\"}" \
    http://boards:8080/api/boards &
done
wait

# Verify all boards created
oc exec <app-ui-pod> -- curl -s http://boards:8080/api/boards | jq 'length'
# Expected: Shows increased number of boards
```

## Error Condition Testing

### Database Failure Simulation
```bash
# Scale down MongoDB temporarily
oc scale deployment boards-mongodb --replicas=0

# Test boards service behavior
oc exec <app-ui-pod> -- curl -s -w "Status: %{http_code}\n" http://boards:8080/api/boards
# Expected: 500 or connection error

# Restore MongoDB
oc scale deployment boards-mongodb --replicas=1
```

### Service Unavailability Test
```bash
# Scale down boards service
oc scale dc boards --replicas=0

# Test app-ui behavior when boards unavailable
oc exec <app-ui-pod> -- curl -s -w "Status: %{http_code}\n" http://boards:8080/api/boards
# Expected: Connection refused or timeout

# Restore boards service
oc scale dc boards --replicas=1
```

## Monitoring and Observability

### Log Analysis
```bash
# Check application logs for errors
oc logs <boards-pod> | grep -i error
oc logs <app-ui-pod> | grep -i error
oc logs <context-scraper-pod> | grep -i error
oc logs <mongodb-pod> | grep -i error
# Expected: No critical errors
```

### Resource Usage
```bash
# Check resource consumption
oc top pods
# Expected: Reasonable CPU/memory usage

# Check pod status
oc get pods -o wide
# Expected: All pods Running with 1/1 ready
```

### Event Monitoring
```bash
# Check cluster events for issues
oc get events --sort-by='.lastTimestamp' | tail -20
# Expected: No error events related to our services
```

## Test Automation Script

### Complete Test Suite
```bash
#!/bin/bash
# comprehensive-test.sh

echo "=== Starting Comprehensive Test Suite ==="

# Get pod names
MONGODB_POD=$(oc get pods -l app=boards-mongodb -o jsonpath='{.items[0].metadata.name}')
BOARDS_POD=$(oc get pods -l app=boards -o jsonpath='{.items[0].metadata.name}')
APPUI_POD=$(oc get pods -l app=app-ui -o jsonpath='{.items[0].metadata.name}')
SCRAPER_POD=$(oc get pods -l app=context-scraper -o jsonpath='{.items[0].metadata.name}')

echo "Testing MongoDB..."
oc exec $MONGODB_POD -- mongo --eval "db.adminCommand('ping')" > /dev/null && echo "✅ MongoDB: OK" || echo "❌ MongoDB: FAIL"

echo "Testing Boards API..."
BOARDS_STATUS=$(oc exec $APPUI_POD -- curl -s -w "%{http_code}" -o /dev/null http://boards:8080/api/boards)
[[ $BOARDS_STATUS == "200" ]] && echo "✅ Boards API: OK" || echo "❌ Boards API: FAIL ($BOARDS_STATUS)"

echo "Testing App-UI..."
APPUI_STATUS=$(oc exec $BOARDS_POD -- curl -s -w "%{http_code}" -o /dev/null http://app-ui:8080)
[[ $APPUI_STATUS == "302" ]] && echo "✅ App-UI: OK" || echo "❌ App-UI: FAIL ($APPUI_STATUS)"

echo "Testing Service Endpoints..."
ENDPOINTS=$(oc get endpoints -o jsonpath='{.items[*].metadata.name}' | wc -w)
[[ $ENDPOINTS -ge 4 ]] && echo "✅ Service Discovery: OK" || echo "❌ Service Discovery: FAIL"

echo "=== Test Suite Complete ==="
```

## Test Results Documentation

### Expected Test Results Summary
- **MongoDB**: All database operations successful
- **Boards Service**: API endpoints responding, data persistence working
- **App-UI**: Service responding, authentication flow initiated
- **Context-Scraper**: Service running and responding
- **Integration**: All services can communicate
- **Service Discovery**: DNS resolution and endpoints working
- **Data Flow**: End-to-end data persistence verified

### Success Criteria
✅ All pods in `1/1 Running` state  
✅ All services have populated endpoints  
✅ API calls return expected HTTP status codes  
✅ Database operations complete successfully  
✅ Inter-service communication established  
✅ No critical errors in application logs  
✅ Service discovery working correctly  
✅ Data persistence verified across service restarts
