# Rancher Deployment - Quick Reference

## 📋 Pre-Deployment Checklist

- [ ] Rancher UI access configured
- [ ] Target Kubernetes cluster selected in Rancher
- [ ] Namespace `open-webui` created (or will be auto-created)
- [ ] Storage class available (check: `kubectl get storageclass`)
- [ ] Minimum 8Gi memory available per pod
- [ ] Ingress controller installed (e.g., nginx-ingress)
- [ ] DNS configured to point to your cluster (if using ingress)

## 🚀 Deployment Steps

### 1. Create Model Cache PVC

From Rancher's kubectl shell:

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

### 2. Add Helm Repository (if needed)

**In Rancher UI:**
1. Go to **Apps > Repositories**
2. Click **Create**
3. Name: `open-webui`
4. URL: `https://helm.openwebui.com`
5. Click **Create**

### 3. Install Open WebUI Chart

**In Rancher UI:**
1. Go to **Apps > Charts**
2. Select repository: **open-webui**
3. Find **Open WebUI** chart
4. Click **Install**
5. Namespace: `open-webui`
6. Name: `open-webui`

### 4. Configure Values

Paste into **YAML Values** editor:

```yaml
image:
  repository: ghcr.io/open-webui/open-webui
  tag: main

resources:
  requests:
    cpu: 1000m
    memory: 2Gi
  limits:
    cpu: 4000m
    memory: 8Gi

persistence:
  enabled: true
  size: 10Gi

extraVolumes:
  - name: model-cache
    persistentVolumeClaim:
      claimName: open-webui-model-cache-pvc

extraVolumeMounts:
  - name: model-cache
    mountPath: /app/backend/data/cache/embedding/models

env:
  - name: ENABLE_RAG_HYBRID_SEARCH
    value: "true"
  - name: RAG_RERANKING_MODEL
    value: "cross-encoder/ms-marco-MiniLM-L-6-v2"

service:
  type: ClusterIP
  port: 8080

ingress:
  enabled: true
  className: "nginx"
  annotations:
    nginx.ingress.kubernetes.io/proxy-body-size: "10m"
  hosts:
    - host: open-webui.YOUR-DOMAIN.com  # CHANGE THIS!
      paths:
        - path: /
          pathType: Prefix
```

**Important:** Update `ingress.hosts[0].host` to your domain!

### 5. Click Install

Wait for deployment to complete (typically 2-5 minutes).

## ✅ Verification

### Check Deployment Status

```bash
# Via Rancher kubectl shell
kubectl get pods -n open-webui
kubectl get pvc -n open-webui
kubectl get ingress -n open-webui
```

### Check Logs

**In Rancher UI:**
1. Go to **Workloads > Deployments**
2. Click **open-webui**
3. Click on running pod
4. Click **View Logs**
5. Look for: `INFO: Reranking function initialized`

## 🧪 Testing

### 1. Access Open WebUI

- Via Ingress: `https://open-webui.YOUR-DOMAIN.com`
- Via Port Forward:
  ```bash
  kubectl port-forward svc/open-webui 8080:8080 -n open-webui
  # Then access: http://localhost:8080
  ```

### 2. Get API Token

1. Log into Open WebUI
2. Go to **Settings > Account**
3. Generate/copy API token

### 3. Test Rerank Endpoint

```bash
TOKEN="your-api-token"

curl -X POST https://open-webui.YOUR-DOMAIN.com/api/v1/retrieval/rerank \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "model": "cross-encoder/ms-marco-MiniLM-L-6-v2",
    "query": "What is machine learning?",
    "documents": [
      "Machine learning is AI subset",
      "Python is a language",
      "ML learns from data"
    ],
    "top_n": 2
  }'
```

## 🔧 Common Configurations

### Using External Reranker (Cohere)

**Create secret first:**
```bash
kubectl create secret generic reranker-secrets \
  --from-literal=api-key='your-cohere-api-key' \
  -n open-webui
```

**Update Helm values:**
```yaml
env:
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

### Using ColBERT (Higher Accuracy)

```yaml
resources:
  requests:
    memory: 4Gi
  limits:
    memory: 16Gi

env:
  - name: RAG_RERANKING_MODEL
    value: "jinaai/jina-colbert-v2"
```

### Enable TLS/HTTPS

```yaml
ingress:
  annotations:
    cert-manager.io/cluster-issuer: "letsencrypt-prod"
  tls:
    - secretName: open-webui-tls
      hosts:
        - open-webui.YOUR-DOMAIN.com
```

## 🐛 Troubleshooting

### Pod Not Starting

**Check:**
```bash
kubectl describe pod -l app.kubernetes.io/name=open-webui -n open-webui
kubectl logs -l app.kubernetes.io/name=open-webui -n open-webui
```

**Common fixes:**
- Increase memory: Edit app in Rancher, increase `resources.limits.memory`
- Check PVC: `kubectl get pvc -n open-webui`
- Check storage class: `kubectl get storageclass`

### Rerank Returns 503

**Check configuration:**
```bash
kubectl exec deployment/open-webui -n open-webui -- env | grep RAG
```

**Verify:**
- `ENABLE_RAG_HYBRID_SEARCH=true`
- `RAG_RERANKING_MODEL` is set

**Fix:** Restart deployment in Rancher UI (Workloads > Deployments > Redeploy)

### Out of Memory

**Increase limits:**
1. In Rancher: **Apps > Installed Apps**
2. Click three dots → **Edit/Upgrade**
3. Update `resources.limits.memory: 16Gi`
4. Click **Upgrade**

### Ingress Not Working

**Check:**
```bash
kubectl get ingress -n open-webui
kubectl describe ingress open-webui -n open-webui
```

**Verify:**
- Ingress controller is running
- DNS points to cluster
- Host matches your domain

## 🔄 Updating

**Via Rancher UI:**
1. **Apps > Installed Apps**
2. Three dots → **Edit/Upgrade**
3. Update values as needed
4. Click **Upgrade**

**Check status:**
```bash
kubectl rollout status deployment/open-webui -n open-webui
```

## 📊 Monitoring

**Resource usage:**
```bash
kubectl top pods -n open-webui
kubectl top nodes
```

**In Rancher UI:**
- **Cluster > Cluster Dashboard** for metrics
- **Workloads > Deployments > open-webui** for logs

## 🗑️ Uninstalling

**Via Rancher UI:**
1. **Apps > Installed Apps**
2. Three dots → **Delete**

**Clean up PVCs:**
```bash
kubectl delete pvc -n open-webui --all
kubectl delete namespace open-webui
```

## 📚 Additional Resources

- **Full Rancher Guide:** `kubernetes/RANCHER_DEPLOYMENT.md`
- **General Deployment:** `kubernetes/RERANK_DEPLOYMENT.md`
- **Implementation Details:** `IMPLEMENTATION_SUMMARY.md`
- **Helm Values Reference:** `kubernetes/helm-values-rerank.yaml`

## 🆘 Support

- GitHub Issues: https://github.com/open-webui/open-webui/issues
- Discord: https://discord.gg/5rJgQTnV4s
- Docs: https://docs.openwebui.com
