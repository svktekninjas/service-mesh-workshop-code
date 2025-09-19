# Service Dependencies and Architecture

## Service Dependency Graph

```mermaid
graph TD
    A[App-UI<br/>Frontend] --> B[Boards API<br/>Backend Service]
    A --> C[Context-Scraper<br/>Utility Service]
    A --> D[Keycloak<br/>SSO Service]
    B --> E[MongoDB<br/>Database]
    
    F[External Users] --> G[OpenShift Router]
    G --> A
    
    style A fill:#e1f5fe
    style B fill:#f3e5f5
    style C fill:#fff3e0
    style D fill:#ffebee
    style E fill:#e8f5e8
```

## Detailed Service Dependencies

### 1. MongoDB (Database Layer)
**Role**: Primary data store for application data
**Dependencies**: None (foundational service)
**Dependents**: Boards Service

#### Configuration
- **Image**: `mongo:3.6`
- **Port**: `27017`
- **Database**: `boardsDevelopment`
- **Authentication**: Enabled with user credentials

#### Critical Dependencies
- **Storage**: Persistent volume for data persistence
- **Network**: Internal cluster networking
- **Security**: User authentication configured

#### Deployment Order: **1st** (Foundation)

### 2. Boards Service (API Layer)
**Role**: REST API for board management operations
**Dependencies**: MongoDB
**Dependents**: App-UI

#### Configuration
- **Runtime**: Node.js 18
- **Port**: `8080`
- **Database Connection**: `boards-mongodb:27017`
- **API Endpoints**: `/api/boards` (GET, POST, PUT, DELETE)

#### Critical Dependencies
```yaml
Environment Variables:
  MONGODB_USER: user164
  MONGODB_PASSWORD: 5gxOnhAx3N6Eyh71
  MONGODB_DATABASE: boardsDevelopment
  MONGODB_SERVICE_HOST: boards-mongodb
  MONGODB_SERVICE_PORT: 27017
```

#### Deployment Order: **2nd** (After MongoDB)

### 3. App-UI (Presentation Layer)
**Role**: Frontend web application and user interface
**Dependencies**: Boards Service, Keycloak (optional)
**Dependents**: None (top-level service)

#### Configuration
- **Runtime**: Node.js 18
- **Port**: `8080`
- **Frontend Framework**: Express.js with templating
- **Authentication**: Keycloak integration (redirects to SSO)

#### Critical Dependencies
- **Boards Service**: For data operations via API calls
- **Keycloak**: For user authentication (optional for basic functionality)
- **Static Assets**: CSS, JavaScript, images

#### Deployment Order: **3rd** (After Boards Service)

### 4. Context-Scraper (Utility Service)
**Role**: Background service for content processing
**Dependencies**: None (standalone service)
**Dependents**: App-UI (optional integration)

#### Configuration
- **Runtime**: Node.js 18
- **Port**: `8080`
- **Function**: Content scraping and processing utilities

#### Critical Dependencies
- **Network**: Internal cluster networking for API access
- **External APIs**: May require internet access for scraping

#### Deployment Order: **4th** (Independent, can be deployed anytime)

## Service Communication Patterns

### 1. Synchronous Communication (HTTP/REST)
```
App-UI ──HTTP GET──> Boards Service ──MongoDB Query──> MongoDB
       <──JSON Response──              <──Query Result──
```

### 2. Authentication Flow
```
User ──HTTP Request──> App-UI ──Redirect──> Keycloak
     <──Auth Redirect──        <──Auth Token──
```

### 3. Data Persistence Flow
```
App-UI ──POST /api/boards──> Boards Service ──INSERT──> MongoDB
       <──Board ID Response──                <──Success──
```

## Network Dependencies

### Internal Service Discovery
| Service | Internal FQDN | Port | Protocol |
|---------|---------------|------|----------|
| MongoDB | `boards-mongodb.default.svc.cluster.local` | 27017 | TCP |
| Boards | `boards.default.svc.cluster.local` | 8080 | HTTP |
| App-UI | `app-ui.default.svc.cluster.local` | 8080 | HTTP |
| Context-Scraper | `context-scraper.default.svc.cluster.local` | 8080 | HTTP |

### External Access
| Service | Route | External URL |
|---------|-------|--------------|
| App-UI | `app-ui-default.apps.<cluster-domain>` | Public HTTP |
| Others | Not exposed | Internal only |

## Deployment Dependencies Matrix

| Service | Requires | Optional | Blocks |
|---------|----------|----------|---------|
| MongoDB | None | - | Boards Service |
| Boards Service | MongoDB | - | App-UI |
| App-UI | None | Boards Service, Keycloak | None |
| Context-Scraper | None | - | None |

## Configuration Dependencies

### Environment Variables
```bash
# MongoDB Configuration
MONGO_INITDB_ROOT_USERNAME=admin
MONGO_INITDB_ROOT_PASSWORD=adminpass
MONGO_INITDB_DATABASE=boardsDevelopment

# Boards Service Configuration  
MONGODB_USER=user164
MONGODB_PASSWORD=5gxOnhAx3N6Eyh71
MONGODB_DATABASE=boardsDevelopment
MONGODB_SERVICE_HOST=boards-mongodb
MONGODB_SERVICE_PORT=27017

# App-UI Configuration
NODE_ENV=production
DEBUG_PORT=5858
```

### Secrets and ConfigMaps
```yaml
# boards-mongodb secret
apiVersion: v1
kind: Secret
metadata:
  name: boards-mongodb
data:
  database-user: dXNlcjE2NA==        # user164
  database-password: NWd4T25oQXgzTjZFeWg3MQ==  # 5gxOnhAx3N6Eyh71
  database-name: Ym9hcmRzRGV2ZWxvcG1lbnQ=      # boardsDevelopment
  database-admin-password: TDVMdlhleUpFbEdSSlRncg==  # admin password
```

## Failure Impact Analysis

### MongoDB Failure
**Impact**: 
- ✅ App-UI: Continues to serve static content
- ❌ Boards Service: Cannot read/write data, API calls fail
- ✅ Context-Scraper: Unaffected (no database dependency)

**Recovery**: Restart MongoDB pod, data persists via PVC

### Boards Service Failure  
**Impact**:
- ✅ App-UI: Static content works, dynamic board features fail
- ✅ MongoDB: Unaffected
- ✅ Context-Scraper: Unaffected

**Recovery**: Restart Boards service, reconnects to MongoDB automatically

### App-UI Failure
**Impact**:
- ❌ User Interface: No web access to application
- ✅ Boards Service: API still functional for direct calls
- ✅ MongoDB: Unaffected
- ✅ Context-Scraper: Unaffected

**Recovery**: Restart App-UI pod, no data loss

### Context-Scraper Failure
**Impact**:
- ✅ All other services: Unaffected (minimal integration)

**Recovery**: Restart Context-Scraper pod

## Scaling Considerations

### Horizontal Scaling Support
| Service | Scalable | Considerations |
|---------|----------|----------------|
| MongoDB | ❌ | Single instance, requires replica set for scaling |
| Boards Service | ✅ | Stateless, can scale horizontally |
| App-UI | ✅ | Stateless, can scale horizontally |
| Context-Scraper | ✅ | Stateless, can scale horizontally |

### Resource Requirements
```yaml
MongoDB:
  requests:
    memory: 256Mi
  limits:
    memory: 512Mi

Boards Service:
  requests:
    memory: 128Mi
    cpu: 100m
  limits:
    memory: 256Mi
    cpu: 500m

App-UI:
  requests:
    memory: 128Mi
    cpu: 100m
  limits:
    memory: 256Mi
    cpu: 500m

Context-Scraper:
  requests:
    memory: 128Mi
    cpu: 100m
  limits:
    memory: 256Mi
    cpu: 500m
```

## Security Dependencies

### Authentication Chain
1. **User** → **App-UI** → **Keycloak** (SSO)
2. **App-UI** → **Boards Service** (Internal, no auth required)
3. **Boards Service** → **MongoDB** (Database user authentication)

### Network Security
- **Internal**: All services communicate within cluster network
- **External**: Only App-UI exposed via OpenShift Route
- **Database**: MongoDB requires username/password authentication
- **Service Mesh**: When enabled, provides mTLS between services

## Monitoring Dependencies

### Health Check Endpoints
| Service | Health Check | Expected Response |
|---------|--------------|-------------------|
| MongoDB | `db.adminCommand('ping')` | `{ "ok" : 1 }` |
| Boards Service | `GET /api/boards` | HTTP 200 |
| App-UI | `GET /` | HTTP 302 (redirect) |
| Context-Scraper | `GET /` | HTTP 404/200 |

### Log Aggregation Points
- **Application Logs**: Each pod's stdout/stderr
- **Database Logs**: MongoDB connection and query logs
- **Access Logs**: OpenShift Router logs for external traffic
- **System Logs**: Kubernetes events and pod lifecycle
