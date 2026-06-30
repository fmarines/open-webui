#!/bin/bash

# Deploy Open WebUI with Rerank Endpoint to Kubernetes
# Usage: ./deploy-rerank.sh [namespace]

set -e

NAMESPACE=${1:-open-webui}
CONTEXT=$(kubectl config current-context)

echo "=========================================="
echo "Open WebUI Rerank Deployment"
echo "=========================================="
echo "Namespace: $NAMESPACE"
echo "Context: $CONTEXT"
echo "=========================================="

# Confirm deployment
read -p "Continue with deployment? (y/n) " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Yy]$ ]]; then
    echo "Deployment cancelled"
    exit 1
fi

# Create namespace if it doesn't exist
echo "[1/7] Creating namespace..."
kubectl create namespace $NAMESPACE --dry-run=client -o yaml | kubectl apply -f -

# Apply ConfigMap
echo "[2/7] Creating ConfigMap..."
kubectl apply -f ./manifest/base/webui-configmap.yaml -n $NAMESPACE

# Apply Secrets (modify before deploying to production!)
echo "[3/7] Creating Secrets..."
kubectl apply -f ./manifest/base/webui-secrets.yaml -n $NAMESPACE

# Apply PVCs
echo "[4/7] Creating Persistent Volume Claims..."
kubectl apply -f ./manifest/base/webui-pvc.yaml -n $NAMESPACE
kubectl apply -f ./manifest/base/webui-model-cache-pvc.yaml -n $NAMESPACE

# Wait for PVCs to be bound
echo "Waiting for PVCs to be bound..."
kubectl wait --for=jsonpath='{.status.phase}'=Bound pvc/open-webui-pvc -n $NAMESPACE --timeout=120s || echo "Warning: open-webui-pvc not bound yet"
kubectl wait --for=jsonpath='{.status.phase}'=Bound pvc/open-webui-model-cache-pvc -n $NAMESPACE --timeout=120s || echo "Warning: model-cache-pvc not bound yet"

# Apply Namespace and Services
echo "[5/7] Creating Namespace and Services..."
kubectl apply -f ./manifest/base/open-webui.yaml -n $NAMESPACE || true
kubectl apply -f ./manifest/base/ollama-service.yaml -n $NAMESPACE
kubectl apply -f ./manifest/base/webui-service.yaml -n $NAMESPACE

# Apply Deployments and StatefulSets
echo "[6/7] Creating Deployments..."
kubectl apply -f ./manifest/base/ollama-statefulset.yaml -n $NAMESPACE
kubectl apply -f ./manifest/base/webui-deployment.yaml -n $NAMESPACE

# Apply Ingress
echo "[7/7] Creating Ingress..."
kubectl apply -f ./manifest/base/webui-ingress.yaml -n $NAMESPACE

echo ""
echo "=========================================="
echo "Deployment initiated!"
echo "=========================================="
echo ""

# Wait for deployment to be ready
echo "Waiting for Open WebUI deployment to be ready..."
kubectl rollout status deployment/open-webui-deployment -n $NAMESPACE --timeout=300s

echo ""
echo "=========================================="
echo "Deployment Status"
echo "=========================================="

# Show deployment status
echo ""
echo "Pods:"
kubectl get pods -n $NAMESPACE

echo ""
echo "Services:"
kubectl get svc -n $NAMESPACE

echo ""
echo "PVCs:"
kubectl get pvc -n $NAMESPACE

echo ""
echo "ConfigMap:"
kubectl get configmap open-webui-config -n $NAMESPACE

echo ""
echo "Ingress:"
kubectl get ingress -n $NAMESPACE

echo ""
echo "=========================================="
echo "Access Information"
echo "=========================================="
echo ""

# Get service info
SERVICE_TYPE=$(kubectl get svc open-webui-service -n $NAMESPACE -o jsonpath='{.spec.type}')
echo "Service Type: $SERVICE_TYPE"

if [ "$SERVICE_TYPE" == "NodePort" ]; then
    NODE_PORT=$(kubectl get svc open-webui-service -n $NAMESPACE -o jsonpath='{.spec.ports[0].nodePort}')
    echo "Access URL: http://<node-ip>:$NODE_PORT"
elif [ "$SERVICE_TYPE" == "LoadBalancer" ]; then
    echo "Waiting for LoadBalancer IP..."
    kubectl get svc open-webui-service -n $NAMESPACE -w &
    WATCH_PID=$!
    sleep 10
    kill $WATCH_PID 2>/dev/null || true
    LB_IP=$(kubectl get svc open-webui-service -n $NAMESPACE -o jsonpath='{.status.loadBalancer.ingress[0].ip}')
    if [ -z "$LB_IP" ]; then
        LB_IP=$(kubectl get svc open-webui-service -n $NAMESPACE -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
    fi
    echo "Access URL: http://$LB_IP:8080"
fi

echo ""
echo "Port Forward (for local access):"
echo "  kubectl port-forward svc/open-webui-service 8080:8080 -n $NAMESPACE"
echo "  Then access: http://localhost:8080"

echo ""
echo "=========================================="
echo "Testing the Rerank Endpoint"
echo "=========================================="
echo ""
echo "1. Get your API token from Open WebUI settings"
echo "2. Test the endpoint:"
echo ""
echo "curl -X POST http://localhost:8080/api/v1/retrieval/rerank \\"
echo "  -H \"Authorization: Bearer YOUR_TOKEN\" \\"
echo "  -H \"Content-Type: application/json\" \\"
echo "  -d '{"
echo "    \"model\": \"cross-encoder/ms-marco-MiniLM-L-6-v2\","
echo "    \"query\": \"What is machine learning?\","
echo "    \"documents\": ["
echo "      \"Machine learning is a subset of AI\","
echo "      \"Python is a programming language\""
echo "    ],"
echo "    \"top_n\": 2"
echo "  }'"
echo ""

echo "=========================================="
echo "Check Logs"
echo "=========================================="
echo ""
echo "kubectl logs -f deployment/open-webui-deployment -n $NAMESPACE"
echo ""

echo "=========================================="
echo "Deployment Complete!"
echo "=========================================="
