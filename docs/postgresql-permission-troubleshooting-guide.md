# PostgreSQL Permission Issues in OpenShift - Troubleshooting Guide for Dummies

## Table of Contents
1. [Understanding the Problem](#understanding-the-problem)
2. [Key Concepts Explained](#key-concepts-explained)
3. [How to Identify the Issue](#how-to-identify-the-issue)
4. [Understanding Why It Happens](#understanding-why-it-happens)
5. [The Fix Explained](#the-fix-explained)
6. [Step-by-Step Resolution](#step-by-step-resolution)
7. [Verification Steps](#verification-steps)
8. [Prevention Tips](#prevention-tips)

---

## Understanding the Problem

### What's Happening in Simple Terms?
Imagine you have a filing cabinet (PostgreSQL database) that needs specific keys (permissions) to open. In OpenShift, the database container is like an employee trying to access this cabinet, but they don't have the right keys. The error message:
```
mkdir: cannot create directory '/var/lib/pgsql/data/userdata': Permission denied
```
This means PostgreSQL can't create folders it needs to store your data.

### Real-World Analogy
It's like trying to save a document on your computer in a folder where you don't have write permissions - Windows or Mac would say "Access Denied".

---

## Key Concepts Explained

### 1. **Container Users (UID/GID)**
- **What it is**: Every process in Linux runs as a user identified by a number (UID)
- **In our case**: PostgreSQL wants to run as user 26 (the postgres user)
- **Analogy**: Like having an employee badge number - PostgreSQL has badge #26

### 2. **Persistent Volume Claims (PVC)**
- **What it is**: A hard drive space that survives even if your container restarts
- **Why it matters**: Your database files need to persist
- **Analogy**: Like a USB drive that stays plugged in even when you restart your computer

### 3. **Security Context Constraints (SCC)**
- **What it is**: OpenShift's security rules about what containers can and can't do
- **Default behavior**: OpenShift assigns random user IDs for security
- **Analogy**: Like building security rules - some employees can access certain floors, others can't

### 4. **InitContainers**
- **What it is**: A container that runs BEFORE your main application
- **Purpose**: Set things up before the main container starts
- **Analogy**: Like a janitor who unlocks doors before employees arrive

---

## How to Identify the Issue

### Step 1: Check Pod Status
```bash
# Look for pods in CrashLoopBackOff or Error state
oc get pods -n default | grep -E '(keycloak|postgres)'
```

**What to look for:**
- `CrashLoopBackOff` = Pod keeps failing and restarting
- `0/1` under READY = Container isn't running properly

### Step 2: Check Pod Logs
```bash
# View the error messages
oc logs <postgresql-pod-name> -n default
```

**Key error messages:**
- `Permission denied` - Classic permission issue
- `cannot create directory` - Can't write to disk
- `mkdir: cannot create` - Folder creation blocked

### Step 3: Inspect the Deployment
```bash
# Check how PostgreSQL is configured
oc get deployment keycloak-postgresql -o yaml -n default | grep -A5 securityContext
```

**Red flags:**
- `securityContext: {}` - No security settings (bad!)
- Missing `runAsUser` - Container doesn't know which user to be

### Step 4: Check Volume Permissions
```bash
# See who owns the volume
oc debug deployment/keycloak-postgresql -n default -- ls -la /var/lib/pgsql/
```

**What you might see:**
- `drwxr-xr-x root root` - Owned by root (UID 0)
- PostgreSQL needs it owned by UID 26

---

## Understanding Why It Happens

### The Permission Mismatch Chain
1. **OpenShift creates a volume** → Owned by root (UID 0)
2. **PostgreSQL starts** → Tries to run as UID 26 (postgres user)
3. **PostgreSQL tries to write** → UID 26 can't write to UID 0's directory
4. **Result** → Permission denied! Pod crashes

### Visual Representation
```
[Volume Created]     [PostgreSQL Starts]     [Tries to Write]
    Owner: root  →   Running as: postgres →  ❌ ACCESS DENIED
     (UID 0)              (UID 26)           (26 ≠ 0)
```

---

## The Fix Explained

### Our Solution Strategy
We use a two-container approach:

1. **InitContainer (The Setup Guy)**
   - Runs as root (UID 0) 
   - Changes folder ownership to PostgreSQL's user (UID 26)
   - Exits after fixing permissions

2. **Main Container (PostgreSQL)**
   - Runs as proper postgres user (UID 26)
   - Can now write to the properly owned folder
   - Database works normally

### Why This Works
```
[InitContainer]          [Volume Fixed]         [PostgreSQL Starts]
 Runs as: root    →    Owner changed to:   →   Running as: postgres
  (UID 0)              postgres (UID 26)           (UID 26)
  
  ✅ Can change         ✅ Ownership            ✅ Can write!
     permissions           matches                 (26 = 26)
```

---

## Step-by-Step Resolution

### Step 1: Create the Fix File
The fix file (`postgres-deployment-fix.yaml`) contains:

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: keycloak-postgresql
  namespace: default
spec:
  template:
    spec:
      # This runs FIRST to fix permissions
      initContainers:
      - name: fix-permissions
        image: busybox
        command: ['sh', '-c']
        args:
          - |
            echo "Fixing permissions..."
            chown -R 26:26 /var/lib/pgsql/data  # Change owner to postgres
            chmod -R 700 /var/lib/pgsql/data     # Set correct permissions
        volumeMounts:
        - name: keycloak-postgresql-claim
          mountPath: /var/lib/pgsql/data
        securityContext:
          runAsUser: 0  # Run as root to change permissions
          
      # This runs AFTER permissions are fixed
      containers:
      - name: keycloak-postgresql
        securityContext:
          runAsUser: 26      # Run as postgres user
          runAsGroup: 26     # Run as postgres group
          fsGroup: 26        # Files created will be owned by this group
```

### Step 2: Apply the Fix
```bash
# Navigate to your project directory
cd /Users/swaroop/SIDKS/RH-SrvMsh/service-mesh-workshop-code

# Apply the fix
oc apply -f config/sso/postgres-deployment-fix.yaml
```

### Step 3: Watch the Magic Happen
```bash
# Monitor the pod starting up
oc get pods -w | grep postgres

# You should see:
# keycloak-postgresql-xxx  0/1  Init:0/1    (InitContainer running)
# keycloak-postgresql-xxx  0/1  PodInitializing  (InitContainer done)
# keycloak-postgresql-xxx  1/1  Running     (PostgreSQL is happy!)
```

---

## Verification Steps

### 1. Check Pod is Running
```bash
oc get pods | grep postgresql
# Should show 1/1 and Running
```

### 2. Check Logs for Success
```bash
oc logs <postgresql-pod-name> | tail -20
# Should show database initialization messages, no errors
```

### 3. Test Database Connection
```bash
oc exec <postgresql-pod-name> -- psql -U postgres -c "SELECT 1"
# Should return: ?column? 1
```

### 4. Verify Keycloak is Happy
```bash
oc get pods | grep keycloak-0
# Should also show Running now that database is available
```

---

## Prevention Tips

### Best Practices to Avoid This Issue

1. **Always Define Security Context**
   - Never leave `securityContext: {}` empty
   - Explicitly set `runAsUser`, `runAsGroup`, and `fsGroup`

2. **Use InitContainers for Setup**
   - Perfect for one-time permission fixes
   - Cleaner than trying to use SCCs

3. **Understand Your Image Requirements**
   - PostgreSQL RHEL images run as UID 26
   - MySQL typically runs as UID 27
   - Check documentation for each database

4. **Test in Dev First**
   - Always test database deployments in development
   - Catch permission issues before production

### Quick Reference - Common Database UIDs
| Database | Default UID | Default GID |
|----------|------------|-------------|
| PostgreSQL (RHEL) | 26 | 26 |
| MySQL (RHEL) | 27 | 27 |
| MongoDB | 184 | 184 |
| MariaDB | 27 | 27 |

---

## Troubleshooting Checklist

If you encounter similar issues, follow this checklist:

- [ ] Check pod status with `oc get pods`
- [ ] Read error logs with `oc logs <pod-name>`
- [ ] Verify deployment has proper `securityContext`
- [ ] Check PVC exists and is bound
- [ ] Confirm volume mount paths are correct
- [ ] Apply initContainer fix if needed
- [ ] Verify fix by checking pod status again
- [ ] Test database connectivity

---

## Common Mistakes to Avoid

1. **Don't just use `anyuid` SCC**
   - It's a security risk
   - Operators might override it
   - Doesn't fix the underlying issue

2. **Don't delete and recreate repeatedly**
   - Without fixing permissions, it won't help
   - You'll just get the same error

3. **Don't run databases as root**
   - Major security vulnerability
   - Against OpenShift best practices

4. **Don't ignore security contexts**
   - They're not optional
   - They prevent these exact issues

---

## Summary

The PostgreSQL permission issue occurs because:
1. OpenShift volumes are created with root ownership
2. PostgreSQL needs to run as user 26
3. User 26 can't write to root-owned directories

The solution uses an InitContainer to:
1. Run as root temporarily
2. Fix the volume permissions
3. Let PostgreSQL run normally

This approach is secure, follows best practices, and solves the problem permanently.

---

## Additional Resources

- [OpenShift Security Context Constraints](https://docs.openshift.com/container-platform/latest/authentication/managing-security-context-constraints.html)
- [PostgreSQL Container Documentation](https://catalog.redhat.com/software/containers/rhscl/postgresql-10-rhel7)
- [Understanding InitContainers](https://kubernetes.io/docs/concepts/workloads/pods/init-containers/)
- [Persistent Volumes in OpenShift](https://docs.openshift.com/container-platform/latest/storage/understanding-persistent-storage.html)