# Rerank Endpoint Deployment Guide

## Overview

This guide covers the deployment of Open WebUI with the new `/v1/rerank` endpoint to Kubernetes using the manifests in this repository.

## What's New

### 1. New API Endpoint

**Endpoint:** `POST /api/v1/retrieval/rerank`

**Purpose:** Rerank documents based on relevance to a query using internal models (CrossEncoder, ColBERT) or external services (Cohere, Jina AI).

**Features:**
- OpenAI/Cohere-compatible API format
- Supports multiple reranking engines
- Configurable via environment variables
- Includes health check endpoint at `/api/v1/retrieval/rerank/config`

### 2. Files Added/Modified

#### New Files:
- `kubernetes/manifest/base/webui-configmap.yaml` - Configuration for reranking
- `kubernetes/manifest/base/webui-secrets.yaml` - API keys for external rerankers
- `kubernetes/manifest/base/webui-model-cache-pvc.yaml` - Persistent storage for models

#### Modified Files:
- `backend/open_webui/routers/retrieval.py` - Added rerank endpoint
- `kubernetes/manifest/base/webui-deployment.yaml` - Updated with env vars and resources
- `kubernetes/manifest/base/kustomization.yaml` - Added new resources
- `kubernetes/manifest/base/webui-ingress.yaml` - Added annotations for larger payloads

## Prerequisites

- Kubernetes cluster (1.19+)
- kubectl configured
- Persistent volume provisioner (for model cache)
- 8GB+ memory available per pod (for running reranking models)

## Quick Start

### 1. Deploy Using Kustomize

```bash
# Deploy all resources
kubectl apply -k ./kubernetes/manifest/base

# Verify deployment
kubectl get pods -n open-webui
kubectl get pvc -n open-webui
kubectl get configmap -n open-webui
```

### 2. Configure Reranking

Edit the ConfigMap to customize reranking settings:

```bash
kubectl edit configmap open-webui-config -n open-webui
```

**Options:**

```yaml
# Use internal CrossEncoder (default)
ENABLE_RAG_HYBRID_SEARCH: "true"
RAG_RERANKING_ENGINE: ""
RAG_RERANKING_MODEL: "cross-encoder/ms-marco-MiniLM-L-6-v2"

# Use external service (e.g., Cohere)
ENABLE_RAG_HYBRID_SEARCH: "true"
RAG_RERANKING_ENGINE: "external"
RAG_RERANKING_MODEL: "rerank-english-v2.0"
RAG_EXTERNAL_RERANKER_URL: "https://api.cohere.ai/v1/rerank"
```

### 3. Set API Key (for External Reranker)

```bash
kubectl create secret generic open-webui-secrets \
  --from-literal=RAG_EXTERNAL_RERANKER_API_KEY='your-api-key-here' \
  -n open-webui \
  --dry-run=client -o yaml | kubectl apply -f -
```

### 4. Access the Service

```bash
# Port forward
kubectl port-forward svc/open-webui-service 8080:8080 -n open-webui

# Or use ingress (update host in webui-ingress.yaml)
kubectl get ingress -n open-webui
```

## Testing the Rerank Endpoint

### Get Authentication Token

First, log in to Open WebUI and get your API token from the UI settings.

### Test Request

```bash
curl -X POST http://localhost:8080/api/v1/retrieval/rerank \
  -H "Authorization: Bearer YOUR_TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "cross-encoder/ms-marco-MiniLM-L-6-v2",
    "query": "What is machine learning?",
    "documents": [
      "Machine learning is a subset of artificial intelligence.",
      "Python is a programming language.",
      "Machine learning algorithms learn from data patterns.",
      "JavaScript is used for web development."
    ],
    "top_n": 2,
    "return_documents": true
  }'
```

### Expected Response

```json
{
  "model": "cross-encoder/ms-marco-MiniLM-L-6-v2",
  "results": [
    {
      "index": 0,
      "relevance_score": 0.9234,
      "document": "Machine learning is a subset of artificial intelligence."
    },
    {
      "index": 2,
      "relevance_score": 0.8756,
      "document": "Machine learning algorithms learn from data patterns."
    }
  ],
  "usage": {
    "total_documents": 4,
    "returned_documents": 2
  }
}
```

### Check Configuration

```bash
curl http://localhost:8080/api/v1/retrieval/rerank/config \
  -H "Authorization: Bearer YOUR_TOKEN"
```

## Configuration Options

### Environment Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `ENABLE_RAG_HYBRID_SEARCH` | `false` | Enable hybrid search and reranking |
| `RAG_RERANKING_ENGINE` | `""` | `""` for internal, `"external"` for external service |
| `RAG_RERANKING_MODEL` | `""` | Model name (e.g., `cross-encoder/ms-marco-MiniLM-L-6-v2`) |
| `RAG_RERANKING_MODEL_AUTO_UPDATE` | `true` | Auto-download/update models |
| `RAG_RERANKING_MODEL_TRUST_REMOTE_CODE` | `true` | Trust remote code in models |
| `RAG_EXTERNAL_RERANKER_URL` | `""` | External reranker API URL |
| `RAG_EXTERNAL_RERANKER_API_KEY` | `""` | External reranker API key |

### Supported Reranking Models

#### Internal Models (via sentence-transformers)

- `cross-encoder/ms-marco-MiniLM-L-6-v2` (default, ~80MB, fast)
- `cross-encoder/ms-marco-MiniLM-L-12-v2` (~120MB, better accuracy)
- `cross-encoder/ms-marco-TinyBERT-L-2-v2` (~35MB, fastest)

#### ColBERT Models

- `jinaai/jina-colbert-v2` (high accuracy, larger)

#### External Services

- Cohere: `https://api.cohere.ai/v1/rerank`
- Jina AI: `https://api.jina.ai/v1/rerank`
- Custom: Deploy your own reranking service

## Resource Requirements

### Minimum (Internal Reranking)

```yaml
resources:
  requests:
    cpu: "1000m"
    memory: "2Gi"
  limits:
    cpu: "4000m"
    memory: "8Gi"
```

### With CUDA (GPU-accelerated)

```yaml
resources:
  limits:
    nvidia.com/gpu: "1"
    memory: "16Gi"
```

Use the CUDA Docker image: `ghcr.io/open-webui/open-webui:cuda`

## Troubleshooting

### Pod Not Starting

```bash
# Check pod status
kubectl describe pod -l app=open-webui -n open-webui

# Check logs
kubectl logs -l app=open-webui -n open-webui --tail=100
```

### Model Not Loading

```bash
# Check if model cache PVC is bound
kubectl get pvc -n open-webui

# Check available storage
kubectl exec -it deployment/open-webui-deployment -n open-webui -- df -h /app/backend/data/cache/embedding/models
```

### Rerank Endpoint Returns 503

1. Check if hybrid search is enabled:
   ```bash
   kubectl get configmap open-webui-config -n open-webui -o yaml | grep ENABLE_RAG_HYBRID_SEARCH
   ```

2. Check if model is configured:
   ```bash
   kubectl get configmap open-webui-config -n open-webui -o yaml | grep RAG_RERANKING_MODEL
   ```

3. Check pod logs for model loading errors:
   ```bash
   kubectl logs -l app=open-webui -n open-webui | grep -i rerank
   ```

### Out of Memory

If the pod is OOMKilled, increase memory limits:

```bash
kubectl edit deployment open-webui-deployment -n open-webui

# Increase memory limits to 16Gi or more
```

## Scaling

### Horizontal Pod Autoscaling

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: open-webui-hpa
  namespace: open-webui
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: open-webui-deployment
  minReplicas: 2
  maxReplicas: 10
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 70
```

**Note:** When scaling horizontally, use a shared cache (e.g., ReadWriteMany PVC or S3) for the model cache.

## Security Considerations

1. **API Key Management:** Use Kubernetes Secrets or external secret management (Vault, AWS Secrets Manager)
2. **Network Policies:** Restrict egress for external reranker calls
3. **RBAC:** Limit access to secrets and configmaps
4. **Rate Limiting:** Configure ingress rate limits for the rerank endpoint

## Monitoring

### Prometheus Metrics

Add ServiceMonitor for metrics collection:

```yaml
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: open-webui-rerank
  namespace: open-webui
spec:
  selector:
    matchLabels:
      app: open-webui
  endpoints:
  - port: http
    path: /metrics
    interval: 30s
```

### Health Checks

The deployment includes health checks:

```yaml
livenessProbe:
  httpGet:
    path: /health
    port: 8080
  initialDelaySeconds: 30
  periodSeconds: 10

readinessProbe:
  httpGet:
    path: /health
    port: 8080
  initialDelaySeconds: 15
  periodSeconds: 5
```

## Integration Examples

### Python Client

```python
import requests

def rerank_documents(query: str, documents: list[str], api_key: str) -> dict:
    response = requests.post(
        "http://open-webui.example.com/api/v1/retrieval/rerank",
        headers={
            "Authorization": f"Bearer {api_key}",
            "Content-Type": "application/json"
        },
        json={
            "model": "cross-encoder/ms-marco-MiniLM-L-6-v2",
            "query": query,
            "documents": documents,
            "top_n": 3,
            "return_documents": True
        }
    )
    return response.json()

# Usage
results = rerank_documents(
    "What is AI?",
    ["AI is artificial intelligence", "Python is a language", "ML learns from data"],
    "your-api-key"
)
```

### LangChain Integration

```python
from langchain.retrievers import ContextualCompressionRetriever
from langchain.retrievers.document_compressors import CohereRerank

# Point to your Open WebUI rerank endpoint
compressor = CohereRerank(
    client=None,  # Custom client
    top_n=3,
    cohere_api_base="http://open-webui.example.com/api/v1/retrieval",
    cohere_api_key="your-api-key"
)

compression_retriever = ContextualCompressionRetriever(
    base_compressor=compressor,
    base_retriever=base_retriever
)
```

## Updating

### Rolling Update

```bash
# Update image version
kubectl set image deployment/open-webui-deployment \
  open-webui=ghcr.io/open-webui/open-webui:v1.0.1 \
  -n open-webui

# Check rollout status
kubectl rollout status deployment/open-webui-deployment -n open-webui
```

### Rollback

```bash
kubectl rollout undo deployment/open-webui-deployment -n open-webui
```

## Support

For issues or questions:
- GitHub Issues: https://github.com/open-webui/open-webui/issues
- Documentation: https://docs.openwebui.com/
- Discord: https://discord.gg/5rJgQTnV4s
