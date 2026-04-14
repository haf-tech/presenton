# Presenton OpenShift Deployment Guide

This directory contains all necessary manifests and instructions to deploy Presenton on OpenShift.

## Overview

The OpenShift deployment includes:
- **Deployment**: Main application with FastAPI backend, Next.js frontend, and MCP server
- **Service**: Internal cluster networking
- **Route**: External HTTPS access
- **PersistentVolumeClaim**: Data persistence for presentations, ChromaDB, and uploads
- **ConfigMap**: Application configuration
- **Secret**: API keys and sensitive data

## Prerequisites

1. **OpenShift Cluster Access**
   - `oc` CLI installed and configured
   - Logged into your OpenShift cluster: `oc login`

2. **Container Registry**
   - Access to a container registry (Docker Hub, Quay.io, or OpenShift internal registry)
   - Image built and pushed to registry

3. **API Keys** (at least one required)
   - OpenAI API key, OR
   - Google Gemini API key, OR
   - Anthropic Claude API key, OR
   - Ollama instance URL

## Quick Start

### Step 1: Build and Push Container Image

```bash
# Navigate to the presenton directory
cd /path/to/presenton

# Build the image
docker build -t presenton:latest .

# Tag for your registry
docker tag presenton:latest <your-registry>/presenton:latest

# Push to registry
docker push <your-registry>/presenton:latest
```

**For OpenShift Internal Registry:**
```bash
# Login to OpenShift registry
oc registry login

# Tag and push
docker tag presenton:latest default-route-openshift-image-registry.apps.<cluster-domain>/presenton/presenton:latest
docker push default-route-openshift-image-registry.apps.<cluster-domain>/presenton/presenton:latest
```

### Step 2: Create OpenShift Project

```bash
oc new-project presenton
```

### Step 3: Configure Secrets

```bash
# Copy the template
cp openshift/secret.yaml.template openshift/secret.yaml

# Edit with your API keys
vi openshift/secret.yaml

# Apply the secret
oc apply -f openshift/secret.yaml
```

**Important:** Never commit `secret.yaml` to version control!

### Step 4: Update Deployment Image

Edit `openshift/deployment.yaml` and update the image reference:

```yaml
spec:
  containers:
  - name: presenton
    image: <your-registry>/presenton:latest  # Update this line
```

### Step 5: Deploy to OpenShift

```bash
# Apply all manifests
oc apply -f openshift/configmap.yaml
oc apply -f openshift/pvc.yaml
oc apply -f openshift/deployment.yaml
oc apply -f openshift/service.yaml
oc apply -f openshift/route.yaml
```

### Step 6: Access the Application

```bash
# Get the route URL
oc get route presenton

# Output example:
# NAME        HOST/PORT                                    PATH   SERVICES    PORT     TERMINATION
# presenton   presenton-presenton.apps.cluster.example.com        presenton   nextjs   edge
```

Open the URL in your browser: `https://presenton-presenton.apps.cluster.example.com`

## Configuration

### LLM Provider Configuration

Edit `openshift/configmap.yaml` to change the LLM provider:

```yaml
data:
  llm-provider: "openai"  # Options: openai, google, anthropic, ollama, custom
  openai-model: "gpt-4o"
  google-model: "models/gemini-2.0-flash"
  anthropic-model: "claude-3-5-sonnet-20241022"
```

Apply changes:
```bash
oc apply -f openshift/configmap.yaml
oc rollout restart deployment/presenton
```

### Image Provider Configuration

```yaml
data:
  image-provider: "dall-e-3"  # Options: dall-e-3, gemini_flash, pexels, pixabay
```

### Database Configuration

**Default:** SQLite (file-based, stored in PVC)

**PostgreSQL (Recommended for Production):**

1. Deploy PostgreSQL in OpenShift or use external database
2. Update `openshift/secret.yaml`:
```yaml
stringData:
  database-url: "postgresql://user:password@postgresql:5432/presenton"
```

3. Apply and restart:
```bash
oc apply -f openshift/secret.yaml
oc rollout restart deployment/presenton
```

### Storage Configuration

Default PVC size is 10Gi. To change:

Edit `openshift/pvc.yaml`:
```yaml
spec:
  resources:
    requests:
      storage: 20Gi  # Increase as needed
```

**Note:** PVC cannot be resized after creation. Delete and recreate if needed (data will be lost).

## Monitoring and Troubleshooting

### Check Pod Status

```bash
# List pods
oc get pods

# Watch pod status
oc get pods -w
```

### View Logs

```bash
# Get pod name
POD_NAME=$(oc get pods -l app=presenton -o jsonpath='{.items[0].metadata.name}')

# View logs
oc logs -f $POD_NAME

# View logs from specific container (if multi-container)
oc logs -f $POD_NAME -c presenton
```

### Check Events

```bash
# View recent events
oc get events --sort-by='.lastTimestamp'

# Describe pod for detailed info
oc describe pod $POD_NAME
```

### Common Issues

#### 1. Pod Fails to Start - ImagePullBackOff

**Cause:** Cannot pull container image

**Solution:**
```bash
# Check image name in deployment
oc get deployment presenton -o yaml | grep image:

# Verify image exists in registry
docker pull <your-registry>/presenton:latest

# Update deployment with correct image
oc set image deployment/presenton presenton=<correct-image>
```

#### 2. Pod Fails to Start - CrashLoopBackOff

**Cause:** Application crashes on startup

**Solution:**
```bash
# Check logs for errors
oc logs $POD_NAME

# Common causes:
# - Missing API keys: Check secret configuration
# - Database connection: Verify DATABASE_URL
# - ChromaDB initialization: Check PVC is bound
```

#### 3. PVC Not Binding

**Cause:** No available storage class or insufficient storage

**Solution:**
```bash
# Check PVC status
oc get pvc presenton-data

# Check available storage classes
oc get storageclass

# Update PVC with correct storage class
oc edit pvc presenton-data
```

#### 4. Application Not Accessible

**Cause:** Route not created or misconfigured

**Solution:**
```bash
# Check route
oc get route presenton

# Check service endpoints
oc get endpoints presenton

# Test internal connectivity
oc run -it --rm debug --image=busybox --restart=Never -- wget -O- http://presenton:3000
```

### Health Checks

The deployment includes liveness and readiness probes:

- **Liveness Probe:** Checks if application is running (restarts if fails)
- **Readiness Probe:** Checks if application is ready to serve traffic

View probe status:
```bash
oc describe pod $POD_NAME | grep -A 5 "Liveness\|Readiness"
```

## Scaling

### Horizontal Scaling

**Note:** Due to ChromaDB using PersistentClient with ReadWriteOnce PVC, only 1 replica is supported.

For production with multiple replicas, consider:
1. Deploy separate ChromaDB server
2. Use ReadWriteMany storage class
3. Implement session affinity

### Vertical Scaling

Adjust resource limits in `openshift/deployment.yaml`:

```yaml
resources:
  requests:
    memory: "4Gi"    # Increase for better performance
    cpu: "2000m"
  limits:
    memory: "8Gi"
    cpu: "4000m"
```

Apply changes:
```bash
oc apply -f openshift/deployment.yaml
```

## Backup and Restore

### Backup Data

```bash
# Create backup of PVC data
POD_NAME=$(oc get pods -l app=presenton -o jsonpath='{.items[0].metadata.name}')

# Backup to local machine
oc rsync $POD_NAME:/app_data ./backup/

# Or create a backup pod
oc run backup --image=busybox --restart=Never --rm -it \
  --overrides='{"spec":{"volumes":[{"name":"data","persistentVolumeClaim":{"claimName":"presenton-data"}}],"containers":[{"name":"backup","image":"busybox","command":["tar","czf","/tmp/backup.tar.gz","/app_data"],"volumeMounts":[{"name":"data","mountPath":"/app_data"}]}]}}'
```

### Restore Data

```bash
# Copy backup to pod
oc rsync ./backup/ $POD_NAME:/app_data/

# Restart deployment
oc rollout restart deployment/presenton
```

## Updating the Application

### Update Container Image

```bash
# Build new image
docker build -t presenton:v2 .
docker tag presenton:v2 <your-registry>/presenton:v2
docker push <your-registry>/presenton:v2

# Update deployment
oc set image deployment/presenton presenton=<your-registry>/presenton:v2

# Monitor rollout
oc rollout status deployment/presenton
```

### Rollback

```bash
# View rollout history
oc rollout history deployment/presenton

# Rollback to previous version
oc rollout undo deployment/presenton

# Rollback to specific revision
oc rollout undo deployment/presenton --to-revision=2
```

## Security Considerations

1. **Secrets Management**
   - Never commit `secret.yaml` to version control
   - Use OpenShift Secrets or external secret management (Vault, etc.)
   - Rotate API keys regularly

2. **Network Policies**
   - Consider implementing NetworkPolicies to restrict traffic
   - Limit egress to only required external services

3. **RBAC**
   - Use service accounts with minimal required permissions
   - Implement pod security policies

4. **TLS/SSL**
   - Route uses edge termination by default
   - Consider using cert-manager for automatic certificate management

## Advanced Configuration

### Using External Ollama

```yaml
# In configmap.yaml
data:
  llm-provider: "ollama"

# In deployment.yaml, add environment variable
env:
- name: OLLAMA_URL
  value: "http://ollama-service:11434"
- name: OLLAMA_MODEL
  value: "llama3.2:3b"
```

### Using IBM watsonx.ai

```yaml
# In configmap.yaml
data:
  llm-provider: "custom"

# In secret.yaml
stringData:
  custom-llm-url: "https://us-south.ml.cloud.ibm.com/ml/v1/text/generation"
  custom-llm-api-key: "YOUR_WATSONX_API_KEY"

# In deployment.yaml
env:
- name: CUSTOM_LLM_URL
  valueFrom:
    secretKeyRef:
      name: presenton-secrets
      key: custom-llm-url
- name: CUSTOM_LLM_API_KEY
  valueFrom:
    secretKeyRef:
      name: presenton-secrets
      key: custom-llm-api-key
- name: CUSTOM_MODEL
  value: "ibm/granite-13b-chat-v2"
```

## Cleanup

To remove all resources:

```bash
# Delete all resources
oc delete -f openshift/

# Or delete the entire project
oc delete project presenton
```

**Warning:** This will delete all data including presentations and uploads!

## Support

For issues and questions:
- GitHub Issues: https://github.com/presenton/presenton/issues
- Documentation: https://docs.presenton.ai/
- Discord: https://discord.gg/9ZsKKxudNE

## License

Apache 2.0 - See LICENSE file for details