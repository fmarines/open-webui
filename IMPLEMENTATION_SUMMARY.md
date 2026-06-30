# Rerank Endpoint Implementation Summary

## 🚀 Quick Start: Deploy via Rancher

**Prerequisites:**
- Rancher UI access
- Kubernetes cluster with 8Gi+ available memory
- Persistent volume provisioner configured

**Steps:**

1. **Create Model Cache PVC** (via Rancher kubectl shell):
   ```bash
   kubectl apply -f kubernetes/helm-model-cache-pvc.yaml -n open-webui
   ```

2. **Deploy via Rancher UI:**
   - Go to **Apps > Charts**
   - Search for **"Open WebUI"** (add repo: `https://helm.openwebui.com`)
   - Click **Install**, select namespace: `open-webui`
   - Paste contents from **`kubernetes/helm-values-rerank.yaml`** into YAML editor
   - Update `ingress.hosts[0].host` to your domain
   - Click **Install**

3. **Verify:**
   ```bash
   kubectl get pods -n open-webui
   kubectl get ingress -n open-webui
   ```

4. **Test:**
   - Access Open WebUI via your domain
   - Get API token from Settings
   - Test rerank endpoint (see examples below)

**📖 Full Guide:** See `kubernetes/RANCHER_DEPLOYMENT.md` for detailed instructions

---

## What Was Implemented

### 1. Backend API Endpoint (`retrieval.py`)

**Added to:** `backend/open_webui/routers/retrieval.py`

#### New Pydantic Models:
- `RerankRequest` - Input validation for rerank requests
- `RerankResult` - Individual document ranking result
- `RerankResponse` - Complete API response

#### New API Endpoints:

**POST `/api/v1/retrieval/rerank`**
- Accepts: query + list of documents
- Returns: ranked documents with relevance scores
- Features:
  - Supports internal models (CrossEncoder, ColBERT)
  - Supports external services (Cohere, Jina AI)
  - Configurable top_n filtering
  - Optional document return
  - Full error handling and validation

**GET `/api/v1/retrieval/rerank/config`**
- Returns current reranking configuration
- Shows model status and availability
- Admin-only endpoint

### 2. Kubernetes Manifests

#### New Files Created:

**`kubernetes/manifest/base/webui-configmap.yaml`**
```yaml
Environment Variables:
- ENABLE_RAG_HYBRID_SEARCH: "true"
- RAG_RERANKING_ENGINE: ""
- RAG_RERANKING_MODEL: "cross-encoder/ms-marco-MiniLM-L-6-v2"
- RAG_RERANKING_MODEL_AUTO_UPDATE: "true"
- RAG_RERANKING_MODEL_TRUST_REMOTE_CODE: "true"
- RAG_EXTERNAL_RERANKER_URL: ""
```

**`kubernetes/manifest/base/webui-secrets.yaml`**
```yaml
Secrets:
- RAG_EXTERNAL_RERANKER_API_KEY: ""
```

**`kubernetes/manifest/base/webui-model-cache-pvc.yaml`**
```yaml
Storage:
- 10Gi persistent volume for model cache
- ReadWriteOnce access mode
```

#### Modified Files:

**`kubernetes/manifest/base/webui-deployment.yaml`**
- Added environment variables from ConfigMap
- Added secret references
- Increased resource limits (2Gi → 8Gi memory)
- Added model cache volume mount
- All environment variables marked as optional

**`kubernetes/manifest/base/kustomization.yaml`**
- Added new resources to deployment list
- Maintains proper ordering

**`kubernetes/manifest/base/webui-ingress.yaml`**
- Added `nginx.ingress.kubernetes.io/proxy-body-size: "10m"`
- Added optional rate limiting annotation

### 3. Documentation

**`kubernetes/RERANK_DEPLOYMENT.md`**
Complete deployment guide including:
- Quick start instructions
- Configuration options
- Testing examples
- Troubleshooting guide
- Integration examples
- Security considerations
- Monitoring setup

## API Usage Examples

### Basic Rerank Request

```bash
curl -X POST http://localhost:8080/api/v1/retrieval/rerank \
  -H "Authorization: Bearer YOUR_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "cross-encoder/ms-marco-MiniLM-L-6-v2",
    "query": "What is machine learning?",
    "documents": [
      "Machine learning is a subset of AI",
      "Python is a programming language",
      "ML algorithms learn from data"
    ],
    "top_n": 2,
    "return_documents": true
  }'
```

### Response Format

```json
{
  "model": "cross-encoder/ms-marco-MiniLM-L-6-v2",
  "results": [
    {
      "index": 0,
      "relevance_score": 0.9234,
      "document": "Machine learning is a subset of AI"
    },
    {
      "index": 2,
      "relevance_score": 0.8756,
      "document": "ML algorithms learn from data"
    }
  ],
  "usage": {
    "total_documents": 3,
    "returned_documents": 2
  }
}
```

## Deployment Instructions

### Option 1: Helm via Rancher (Recommended)

**Step 1: Create Model Cache PVC**
```bash
# Create namespace first (if not exists)
kubectl create namespace open-webui

# Create PVC for model cache
kubectl apply -f kubernetes/helm-model-cache-pvc.yaml -n open-webui
```

**Step 2: Deploy via Rancher UI**
1. Navigate to **Apps > Charts** in Rancher
2. Search for **"Open WebUI"** or add repository: `https://helm.openwebui.com`
3. Click **Install**
4. Select **Namespace**: `open-webui`
5. In **YAML Values** editor, paste contents from `kubernetes/helm-values-rerank.yaml`
6. Customize values:
   - Update `ingress.hosts[0].host` to your domain
   - Set `RAG_RERANKING_MODEL` if using different model
   - Configure external reranker if needed
7. Click **Install**

**Step 3: Verify Deployment**
```bash
kubectl get pods -n open-webui
kubectl get pvc -n open-webui
kubectl get ingress -n open-webui
```

### Option 2: Helm via CLI

```bash
# Add Helm repository
helm repo add open-webui https://helm.openwebui.com
helm repo update

# Create namespace
kubectl create namespace open-webui

# Create model cache PVC
kubectl apply -f kubernetes/helm-model-cache-pvc.yaml -n open-webui

# Install with custom values
helm install open-webui open-webui/open-webui \
  -n open-webui \
  -f kubernetes/helm-values-rerank.yaml

# Verify deployment
helm status open-webui -n open-webui
kubectl get pods -n open-webui
```

### Option 3: Using Kustomize (Manual Manifests)

```bash
# Apply all resources
kubectl apply -k ./kubernetes/manifest/base

# Verify deployment
kubectl get pods -n open-webui
kubectl get pvc -n open-webui
kubectl get configmap -n open-webui
kubectl get secrets -n open-webui
```

## Configuration Scenarios

### Scenario 1: Internal CrossEncoder (Default)

**Helm Values (`helm-values-rerank.yaml`):**
```yaml
env:
  - name: ENABLE_RAG_HYBRID_SEARCH
    value: "true"
  - name: RAG_RERANKING_ENGINE
    value: ""  # Empty for internal
  - name: RAG_RERANKING_MODEL
    value: "cross-encoder/ms-marco-MiniLM-L-6-v2"
```

**Pros:** No external dependencies, free, fast  
**Cons:** Requires ~2Gi memory, models download on first use

### Scenario 2: External Cohere

**Helm Values:**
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

**Create secret first:**
```bash
kubectl create secret generic reranker-secrets \
  --from-literal=api-key='your-cohere-api-key' \
  -n open-webui
```

**Pros:** No local compute, managed service, highly accurate  
**Cons:** Requires API key, costs money, external dependency

### Scenario 3: ColBERT (High Accuracy)

**Helm Values:**
```yaml
resources:
  requests:
    memory: 4Gi
  limits:
    memory: 16Gi

env:
  - name: ENABLE_RAG_HYBRID_SEARCH
    value: "true"
  - name: RAG_RERANKING_ENGINE
    value: ""
  - name: RAG_RERANKING_MODEL
    value: "jinaai/jina-colbert-v2"
```

**Pros:** State-of-the-art accuracy, no external dependencies  
**Cons:** Requires more memory (~4Gi+), slower inference

## Resource Requirements

| Configuration | CPU Request | Memory Request | CPU Limit | Memory Limit | Storage |
|---------------|-------------|----------------|-----------|--------------|---------|
| **Default** | 1000m | 2Gi | 4000m | 8Gi | 10Gi |
| **With ColBERT** | 2000m | 4Gi | 4000m | 16Gi | 20Gi |
| **External Only** | 500m | 1Gi | 2000m | 4Gi | 5Gi |
| **GPU-enabled** | 2000m | 4Gi | 4000m | 16Gi + 1 GPU | 20Gi |

## Testing Checklist

- [ ] Endpoint responds to POST requests
- [ ] Authentication validates JWT tokens
- [ ] Documents are reranked by relevance
- [ ] `top_n` parameter filters results correctly
- [ ] `return_documents` parameter works
- [ ] Config endpoint returns current settings
- [ ] Error handling works (empty query, no documents)
- [ ] Model downloads successfully on first use
- [ ] PVC is properly mounted and writable
- [ ] Resources are within limits
- [ ] Logs show no errors
- [ ] Ingress routes traffic correctly

## Troubleshooting Common Issues

### Issue: 503 Service Unavailable

**Cause:** Reranking model not loaded or hybrid search disabled

**Fix:**
```bash
kubectl edit configmap open-webui-config -n open-webui
# Set ENABLE_RAG_HYBRID_SEARCH: "true"

kubectl rollout restart deployment/open-webui-deployment -n open-webui
```

### Issue: OOMKilled

**Cause:** Insufficient memory for model

**Fix:**
```bash
kubectl edit deployment open-webui-deployment -n open-webui
# Increase memory limits to 16Gi
```

### Issue: PVC Pending

**Cause:** No storage provisioner or insufficient capacity

**Fix:**
```bash
# Check available storage classes
kubectl get storageclass

# Update PVC with correct storage class
kubectl edit pvc open-webui-model-cache-pvc -n open-webui
```

## Next Steps

### 1. Deploy via Rancher (Recommended)

```bash
# Step 1: Create model cache PVC
kubectl create namespace open-webui
kubectl apply -f kubernetes/helm-model-cache-pvc.yaml -n open-webui

# Step 2: Deploy via Rancher UI
# - Go to Apps > Charts
# - Search for "Open WebUI"
# - Paste contents from kubernetes/helm-values-rerank.yaml
# - Update ingress host and other values
# - Click Install

# Step 3: Wait for deployment
kubectl get pods -n open-webui -w
```

### 2. Test the Rerank Endpoint

```bash
# Port forward to local machine
kubectl port-forward svc/open-webui 8080:8080 -n open-webui

# Get API token from Open WebUI settings, then test:
curl -X POST http://localhost:8080/api/v1/retrieval/rerank \
  -H "Authorization: Bearer YOUR_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "cross-encoder/ms-marco-MiniLM-L-6-v2",
    "query": "test query",
    "documents": ["doc1", "doc2"],
    "top_n": 2
  }'
```

### 3. Monitor Deployment

```bash
# Check logs
kubectl logs -f deployment/open-webui -n open-webui

# Check resource usage
kubectl top pods -n open-webui

# Check PVC usage
kubectl get pvc -n open-webui
```

### 4. Production Readiness Checklist

- [ ] **Persistence:** Model cache PVC created and bound
- [ ] **Resources:** Memory limits set appropriately (8Gi+ for internal models)
- [ ] **Ingress:** Domain configured, TLS certificate installed
- [ ] **Secrets:** External reranker API keys stored securely
- [ ] **Monitoring:** Prometheus/Grafana dashboards configured
- [ ] **Backup:** PVC backup strategy implemented
- [ ] **Scaling:** HPA configured if needed (for external reranker)
- [ ] **Network:** Network policies configured
- [ ] **Security:** RBAC roles properly defined
- [ ] **Testing:** Rerank endpoint tested and working

## Files Changed/Created

### Backend
- ✅ `backend/open_webui/routers/retrieval.py` - Added rerank endpoint

### Kubernetes Manifests
- ✅ `kubernetes/manifest/base/webui-configmap.yaml` (new)
- ✅ `kubernetes/manifest/base/webui-secrets.yaml` (new)
- ✅ `kubernetes/manifest/base/webui-model-cache-pvc.yaml` (new)
- ✅ `kubernetes/manifest/base/webui-deployment.yaml` (modified)
- ✅ `kubernetes/manifest/base/kustomization.yaml` (modified)
- ✅ `kubernetes/manifest/base/webui-ingress.yaml` (modified)

### Helm/Rancher Deployment
- ✅ `kubernetes/helm-values-rerank.yaml` (new) - Helm values for rerank support
- ✅ `kubernetes/helm-model-cache-pvc.yaml` (new) - Model cache PVC for Helm

### Documentation
- ✅ `kubernetes/RANCHER_DEPLOYMENT.md` (new) - Complete Rancher deployment guide
- ✅ `kubernetes/RERANK_DEPLOYMENT.md` (new) - General deployment guide
- ✅ `IMPLEMENTATION_SUMMARY.md` (new) - This file
- ✅ `kubernetes/deploy-rerank.sh` (new) - Automated deployment script

## Compatibility

- **Kubernetes:** 1.19+
- **Docker Image:** `ghcr.io/open-webui/open-webui:main` (or newer)
- **Python:** 3.11+
- **Required Libraries:** Already in requirements.txt
  - sentence-transformers==5.1.2
  - colbert-ai==0.2.21
  - rank-bm25==0.2.2

## API Compatibility

The endpoint is compatible with:
- **Cohere Rerank API** format
- **Jina AI Rerank API** format
- **LangChain** ContextualCompressionRetriever
- **Custom clients** expecting OpenAI-style responses

## Support & References

- **GitHub Repository:** https://github.com/open-webui/open-webui
- **Documentation:** https://docs.openwebui.com/
- **Discord Community:** https://discord.gg/5rJgQTnV4s
- **Helm Charts:** https://github.com/open-webui/helm-charts
