# OpenShift Compatibility Changes Summary

This document summarizes all changes made to make Presenton compatible with OpenShift.

## Overview

All changes are minimal and focused solely on OpenShift compatibility. No business logic, dependencies, or API endpoints were modified.

## Modified Files (7 files)

### 1. Dockerfile
**Changes:**
- Added non-root user `appuser` (UID/GID 1001)
- Removed nginx installation
- Changed EXPOSE port from 80 to 8080
- Added proper directory permissions for OpenShift random UID support
- Added USER directive to run as non-root

**Key Lines:**
```dockerfile
RUN groupadd -r appuser --gid=1001 && \
    useradd -r -g appuser --uid=1001 appuser

RUN mkdir -p /app_data /tmp/presenton && \
    chown -R appuser:appuser /app /app_data /tmp/presenton && \
    chmod -R 775 /app /app_data /tmp/presenton

USER appuser
EXPOSE 8080
```

### 2. start.js
**Changes:**
- Changed Next.js host binding from `127.0.0.1` to `0.0.0.0`
- Removed entire `startNginx()` function (lines 194-212)
- Removed `startNginx()` call from main function

**Reason:** OpenShift Routes replace nginx functionality

### 3. servers/fastapi/server.py
**Changes:**
- Changed host from `127.0.0.1` to `0.0.0.0`

**Before:**
```python
host="127.0.0.1",
```

**After:**
```python
host="0.0.0.0",
```

### 4. servers/fastapi/mcp_server.py
**Changes:**
- Changed host from `127.0.0.1` to `0.0.0.0`

**Before:**
```python
host="127.0.0.1",
```

**After:**
```python
host="0.0.0.0",
```

### 5. servers/fastapi/services/icon_finder_service.py
**Changes:**
- Added `import os`
- Made ChromaDB path configurable via environment variable
- Made model download path configurable via environment variable

**Before:**
```python
self.client = chromadb.PersistentClient(
    path="chroma", settings=Settings(anonymized_telemetry=False)
)
self.embedding_function.DOWNLOAD_PATH = "chroma/models"
```

**After:**
```python
chroma_path = os.getenv("CHROMA_DB_PATH", "chroma")
self.client = chromadb.PersistentClient(
    path=chroma_path, settings=Settings(anonymized_telemetry=False)
)
model_path = os.getenv("CHROMA_MODEL_PATH", "chroma/models")
self.embedding_function.DOWNLOAD_PATH = model_path
```

### 6. servers/fastapi/utils/get_layout_by_name.py
**Changes:**
- Added `import os`
- Made Next.js URL configurable via environment variable

**Before:**
```python
url = f"http://localhost/api/template?group={layout_name}"
```

**After:**
```python
base_url = os.getenv("NEXTJS_URL", "http://localhost:3000")
url = f"{base_url}/api/template?group={layout_name}"
```

### 7. servers/fastapi/api/v1/ppt/endpoints/layouts.py
**Changes:**
- Added `import os`
- Made Next.js URL configurable via environment variable

**Before:**
```python
url = "http://localhost:3000/api/layouts"
```

**After:**
```python
base_url = os.getenv("NEXTJS_URL", "http://localhost:3000")
url = f"{base_url}/api/layouts"
```

## New Files Created (7 files)

### OpenShift Manifests

1. **openshift/deployment.yaml** - Main application deployment
   - Configures pod with proper security context
   - Sets up environment variables
   - Mounts persistent volume
   - Includes health checks

2. **openshift/service.yaml** - Kubernetes service for internal networking
   - Exposes ports: 8080 (http), 3000 (nextjs), 8000 (fastapi), 8001 (mcp)

3. **openshift/route.yaml** - OpenShift route for external access
   - Provides HTTPS access via edge termination
   - Routes to Next.js frontend (port 3000)

4. **openshift/pvc.yaml** - Persistent volume claim
   - 10Gi storage for data persistence
   - ReadWriteOnce access mode

5. **openshift/configmap.yaml** - Application configuration
   - LLM provider settings
   - Model configurations
   - Feature flags

6. **openshift/secret.yaml.template** - Secret template
   - API keys for various providers
   - Database connection string
   - Must be copied and filled with actual values

7. **openshift/README.md** - Comprehensive deployment guide
   - Quick start instructions
   - Configuration options
   - Troubleshooting guide
   - Backup/restore procedures

## Environment Variables Added

The following environment variables are now configurable:

- `CHROMA_DB_PATH` - ChromaDB storage path (default: "chroma")
- `CHROMA_MODEL_PATH` - ONNX model download path (default: "chroma/models")
- `NEXTJS_URL` - Next.js service URL (default: "http://localhost:3000")

All existing environment variables remain unchanged.

## Key OpenShift Compatibility Features

### Security
✅ Runs as non-root user (UID 1001)
✅ No privileged operations required
✅ Compatible with restricted SCC
✅ Proper file permissions for random UID

### Networking
✅ Binds to 0.0.0.0 instead of localhost
✅ Uses non-privileged ports (>1024)
✅ OpenShift Routes for external access
✅ Service-based internal communication

### Storage
✅ PersistentVolumeClaim for data
✅ Configurable paths via environment variables
✅ Proper permissions for volume mounts

### Configuration
✅ ConfigMap for non-sensitive settings
✅ Secrets for API keys
✅ Environment variable injection
✅ Easy updates without rebuilding

## Deployment Process

1. Build and push container image
2. Create OpenShift project
3. Configure secrets with API keys
4. Apply all manifests
5. Access via OpenShift Route

See `openshift/README.md` for detailed instructions.

## Testing Checklist

- [ ] Container builds successfully
- [ ] Pod starts without errors
- [ ] Application accessible via Route
- [ ] LLM provider works correctly
- [ ] Image generation works
- [ ] Presentations can be created
- [ ] Data persists across pod restarts
- [ ] ChromaDB initializes correctly

## Rollback Plan

If issues occur, rollback is simple:

```bash
# Rollback to previous version
oc rollout undo deployment/presenton

# Or delete and redeploy
oc delete -f openshift/
# Fix issues, then redeploy
oc apply -f openshift/
```

## Known Limitations

1. **Single Replica Only**: Due to ChromaDB PersistentClient using ReadWriteOnce PVC, only 1 pod replica is supported
2. **No Horizontal Scaling**: Cannot scale horizontally without deploying separate ChromaDB server
3. **Port 1455**: OAuth callback port (1455) is not exposed in OpenShift deployment (OAuth features may not work)

## Future Improvements

Consider for production deployments:
- Separate ChromaDB server deployment for horizontal scaling
- External PostgreSQL database
- Redis for session management
- Separate image generation service
- Monitoring and alerting setup

## Support

For issues related to these changes:
1. Check `openshift/README.md` troubleshooting section
2. Review pod logs: `oc logs -f <pod-name>`
3. Check events: `oc get events`
4. Verify configuration: `oc describe deployment presenton`

## License

All changes maintain Apache 2.0 license compatibility.