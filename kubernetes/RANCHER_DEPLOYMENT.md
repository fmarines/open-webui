# Deploy Open WebUI with Rerank Endpoint via Rancher

## Quick Start Guide

This guide walks you through deploying Open WebUI with the rerank endpoint using Rancher's UI.

## Prerequisites

- Access to Rancher dashboard
- Kubernetes cluster connected to Rancher
- At least 8Gi available memory per pod
- Persistent volume provisioner configured

## Deployment Steps

### Step 1: Create Namespace (Optional)

If you don't have an `open-webui` namespace:

1. In Rancher, navigate to your cluster
2. Go to **Projects/Namespaces**
3. Click **Create Namespace**
4. Name: `open-webui`
5. Click **Create**

### Step 2: Create Model Cache PVC

**Option A: Via Rancher UI**

1. Navigate to **Storage > PersistentVolumeClaims**
2. Click **Create**
3. Fill in details:
   - **Name:** `open-webui-model-cache-pvc`
   - **Namespace:** `open-webui`
   - **Storage Class:** Select your storage class (or leave default)
   - **Capacity:** `10Gi` (or more depending on models)
   - **Access Mode:** `ReadWriteOnce`
4. Click **Create**

**Option B: Via kubectl (from Rancher's kubectl shell)**

1. Click the **kubectl Shell** button (terminal icon) in Rancher
2. Run:
```bash
kubectl create namespace open-webui
kubectl apply -f - <<EOF
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: open-webui-model-cache-pvc
  namespace: open-webui
spec:
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 10Gi
EOF
```

### Step 3: Add Helm Repository (if not already added)

1. In Rancher, go to **Apps > Repositories**
2. Click **Create**
3. Fill in:
   - **Name:** `open-webui`
   - **Index URL:** `https://helm.openwebui.com`
4. Click **Create**
5. Wait for repository to sync (status should show "Active")

### Step 4: Install Open WebUI with Rerank Support

1. Navigate to **Apps > Charts**
2. Select repository: **open-webui**
3. Find and click **Open WebUI** chart
4. Click **Install**
5. Fill in installation form:
   - **Namespace:** `open-webui`
   - **Name:** `open-webui` (or your preferred name)

### Step 5: Configure Helm Values

In the **YAML Values** editor at the bottom, paste the following (or copy from `kubernetes/helm-values-rerank.yaml`):

```yaml
# Image configuration
image:
  repository: ghcr.io/open-webui/open-webui
  tag: main
  pullPolicy: IfNotPresent

# Resources for reranking models
resources:
  requests:
    cpu: 1000m
    memory: 2Gi
  limits:
    cpu: 4000m
    memory: 8Gi

# Persistence
persistence:
  enabled: true
  size: 10Gi
  accessModes:
    - ReadWriteOnce

# Model cache volume
extraVolumes:
  - name: model-cache
    persistentVolumeClaim:
      claimName: open-webui-model-cache-pvc

extraVolumeMounts:
  - name: model-cache
    mountPath: /app/backend/data/cache/embedding/models

# Reranking configuration
env:
  - name: OLLAMA_BASE_URL
    value: "http://ollama.open-webui.svc.cluster.local:11434"
  
  - name: ENABLE_RAG_HYBRID_SEARCH
    value: "true"
  
  - name: RAG_RERANKING_ENGINE
    value: ""
  
  - name: RAG_RERANKING_MODEL
    value: "cross-encoder/ms-marco-MiniLM-L-6-v2"
  
  - name: RAG_RERANKING_MODEL_AUTO_UPDATE
    value: "true"
  
  - name: RAG_RERANKING_MODEL_TRUST_REMOTE_CODE
    value: "true"

# Service
service:
  type: ClusterIP
  port: 8080

# Ingress
ingress:
  enabled: true
  className: "nginx"
  annotations:
    nginx.ingress.kubernetes.io/proxy-body-size: "10m"
  hosts:
    - host: open-webui.example.com  # CHANGE THIS TO YOUR DOMAIN
      paths:
        - path: /
          pathType: Prefix

# Ollama (optional)
ollama:
  enabled: true
  persistence:
    enabled: true
    size: 30Gi
```

**Important:** Update `ingress.hosts[0].host` to your actual domain!

### Step 6: Review and Install

1. Review all settings
2. Click **Install** button at the bottom
3. Wait for deployment to complete

## Step 7: Verify Deployment

### Via Rancher UI

1. Go to **Workloads > Deployments**
2. Find `open-webui` deployment
3. Check status is **Active** and pods are **Running**

### Via kubectl Shell

```bash
# Check pods
kubectl get pods -n open-webui

# Check services
kubectl get svc -n open-webui

# Check ingress
kubectl get ingress -n open-webui

# Check PVCs
kubectl get pvc -n open-webui
```

### Check Logs

1. In Rancher, go to **Workloads > Deployments**
2. Click on `open-webui` deployment
3. Click on the running pod
4. Click **View Logs** button
5. Look for reranking initialization messages:
   ```
   INFO: Loading reranking model: cross-encoder/ms-marco-MiniLM-L-6-v2
   INFO: Reranking function initialized
   ```

## Step 8: Access Open WebUI

### Via Ingress

Navigate to your configured domain (e.g., `https://open-webui.example.com`)

### Via Port Forward (for testing)

1. Click the **kubectl Shell** button in Rancher
2. Run:
```bash
kubectl port-forward svc/open-webui 8080:8080 -n open-webui
```
3. Access: `http://localhost:8080`

## Step 9: Test Rerank Endpoint

### Get API Token

1. Log into Open WebUI
2. Go to **Settings > Account**
3. Click **API Keys** or **Generate API Key**
4. Copy your token

### Test the Endpoint

From Rancher's kubectl shell or your local terminal:

```bash
# Set your token
TOKEN="your-api-token-here"

# Test rerank endpoint
curl -X POST http://open-webui.example.com/api/v1/retrieval/rerank \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "cross-encoder/ms-marco-MiniLM-L-6-v2",
    "query": "What is machine learning?",
    "documents": [
      "Machine learning is a subset of artificial intelligence",
      "Python is a programming language",
      "Machine learning algorithms learn from data"
    ],
    "top_n": 2,
    "return_documents": true
  }'
```

Expected response:
```json
{
  "model": "cross-encoder/ms-marco-MiniLM-L-6-v2",
  "results": [
    {
      "index": 0,
      "relevance_score": 0.9234,
      "document": "Machine learning is a subset of artificial intelligence"
    },
    {
      "index": 2,
      "relevance_score": 0.8756,
      "document": "Machine learning algorithms learn from data"
    }
  ],
  "usage": {
    "total_documents": 3,
    "returned_documents": 2
  }
}
```

## Configuration Options

### Using External Reranker (e.g., Cohere)

If you want to use an external reranking service instead of internal models:

#### Step 1: Create Secret for API Key

In Rancher's kubectl shell:

```bash
kubectl create secret generic reranker-secrets \
  --from-literal=api-key='your-cohere-api-key' \
  -n open-webui
```

#### Step 2: Update Helm Values

Edit your Open WebUI app in Rancher:

1. Go to **Apps > Installed Apps**
2. Click the three dots next to **open-webui**
3. Click **Edit/Upgrade**
4. In YAML values, update the `env` section:

```yaml
env:
  - name: ENABLE_RAG_HYBRID_SEARCH
    value: "true"
  
  - name: RAG_RERANKING_ENGINE
    value: "external"
  
  - name: RAG_RERANKING_MODEL
    value: "rerank-english-v2.0"
  
  - name: RAG_EXTERNAL_RERANKER_URL
    value: "https://api.cohere.ai/v1/rerank"
  
  - name: RAG_EXTERNAL_RERANKER_API_KEY
    valueFrom:
      secretKeyRef:
        name: reranker-secrets
        key: api-key
```

5. Click **Upgrade**

### Using Different Internal Models

Edit Helm values and change the model:

```yaml
env:
  - name: RAG_RERANKING_MODEL
    value: "cross-encoder/ms-marco-MiniLM-L-12-v2"  # Better accuracy
    # OR
    # value: "cross-encoder/ms-marco-TinyBERT-L-2-v2"  # Faster, smaller
    # OR
    # value: "jinaai/jina-colbert-v2"  # Best accuracy, needs 4Gi+ memory
```

**Note:** For larger models like ColBERT, increase memory limits:

```yaml
resources:
  requests:
    memory: 4Gi
  limits:
    memory: 16Gi
```

## Troubleshooting

### Issue: Pod Not Starting / CrashLoopBackOff

**Check logs:**
1. Go to **Workloads > Deployments > open-webui**
2. Click on the pod
3. View logs

**Common causes:**
- Insufficient memory: Increase memory limits
- PVC not bound: Check PVC status
- Model download failed: Check network connectivity

### Issue: PVC Stuck in Pending

**Check storage classes:**
```bash
kubectl get storageclass
```

**Fix:**
Edit the PVC and specify a valid storage class:
```bash
kubectl edit pvc open-webui-model-cache-pvc -n open-webui
```

### Issue: Rerank Endpoint Returns 503

**Check configuration:**
```bash
# Via Rancher kubectl shell
kubectl exec -it deployment/open-webui -n open-webui -- env | grep RAG
```

**Verify hybrid search is enabled:**
- Should see `ENABLE_RAG_HYBRID_SEARCH=true`
- Should see a valid `RAG_RERANKING_MODEL`

**Restart deployment:**
1. Go to **Workloads > Deployments**
2. Click three dots next to **open-webui**
3. Click **Redeploy**

### Issue: Out of Memory

**Increase memory limits:**
1. Go to **Apps > Installed Apps**
2. Click three dots next to **open-webui**
3. Click **Edit/Upgrade**
4. Update resources:
```yaml
resources:
  limits:
    memory: 16Gi  # Increase from 8Gi
```
5. Click **Upgrade**

### Issue: Ingress Not Working

**Check ingress status:**
```bash
kubectl get ingress -n open-webui
kubectl describe ingress open-webui -n open-webui
```

**Verify:**
- Ingress controller is installed
- DNS points to your cluster
- TLS certificate is valid (if using HTTPS)

## Upgrading Open WebUI

### Via Rancher UI

1. Go to **Apps > Installed Apps**
2. Click three dots next to **open-webui**
3. Click **Edit/Upgrade**
4. Update image tag if needed:
```yaml
image:
  tag: latest  # or specific version
```
5. Click **Upgrade**

### Check Upgrade Status

```bash
kubectl rollout status deployment/open-webui -n open-webui
```

## Monitoring

### Resource Usage

1. In Rancher, go to **Cluster > Cluster Dashboard**
2. View resource usage graphs
3. Or use kubectl:
```bash
kubectl top pods -n open-webui
kubectl top nodes
```

### Application Logs

1. **Workloads > Deployments > open-webui**
2. Click on pod
3. Click **View Logs**
4. Enable **Follow** to stream logs

### Metrics (if Prometheus installed)

Add service monitor annotation in Helm values:

```yaml
podAnnotations:
  prometheus.io/scrape: "true"
  prometheus.io/port: "8080"
  prometheus.io/path: "/metrics"
```

## Uninstalling

### Via Rancher UI

1. Go to **Apps > Installed Apps**
2. Click three dots next to **open-webui**
3. Click **Delete**
4. Confirm deletion

### Clean Up PVCs

PVCs are not automatically deleted. To remove them:

```bash
kubectl delete pvc open-webui-pvc -n open-webui
kubectl delete pvc open-webui-model-cache-pvc -n open-webui
```

## Additional Configuration

### Enable TLS/HTTPS

Update ingress section in Helm values:

```yaml
ingress:
  enabled: true
  className: "nginx"
  annotations:
    cert-manager.io/cluster-issuer: "letsencrypt-prod"
    nginx.ingress.kubernetes.io/proxy-body-size: "10m"
  hosts:
    - host: open-webui.example.com
      paths:
        - path: /
          pathType: Prefix
  tls:
    - secretName: open-webui-tls
      hosts:
        - open-webui.example.com
```

### Enable Autoscaling

```yaml
autoscaling:
  enabled: true
  minReplicas: 2
  maxReplicas: 10
  targetCPUUtilizationPercentage: 70
  targetMemoryUtilizationPercentage: 80
```

**Note:** When using autoscaling with internal models, ensure all pods have access to the model cache via a ReadWriteMany PVC or shared storage.

## Support

- **GitHub Issues:** https://github.com/open-webui/open-webui/issues
- **Discord:** https://discord.gg/5rJgQTnV4s
- **Documentation:** https://docs.openwebui.com
- **Helm Charts:** https://github.com/open-webui/helm-charts
