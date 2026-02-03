#!/usr/bin/env bash
# Build API image (if local cluster), then deploy with kustomize.
# Usage: ./deploy.sh [cluster-a|cluster-b|dev|prod|base]

set -e
OVERLAY="${1:-cluster-a}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
K8S_DIR="$REPO_ROOT/k8s"
APP_DIR="$REPO_ROOT/app"
IMAGE_NAME="hello-k8s-api"

# Detect local cluster (Kind/minikube/k3d) to load image
if kubectl config current-context 2>/dev/null | grep -qE '^(kind-|minikube|k3d-)'; then
  echo "Local cluster detected — building and loading image..."
  (cd "$APP_DIR" && docker build -t "$IMAGE_NAME:latest" .)
  case "$(kubectl config current-context)" in
    kind-*)
      kind load docker-image "$IMAGE_NAME:latest" --name "${OVERLAY}" 2>/dev/null || kind load docker-image "$IMAGE_NAME:latest"
      ;;
    minikube)
      (eval "$(minikube docker-env)" && cd "$APP_DIR" && docker build -t "$IMAGE_NAME:latest" .)
      ;;
    k3d-*)
      k3d image import "$IMAGE_NAME:latest" -c "$OVERLAY" 2>/dev/null || true
      ;;
  esac
fi

if [ "$OVERLAY" = "base" ]; then
  kubectl apply -k "$K8S_DIR/base"
else
  kubectl apply -k "$K8S_DIR/overlays/$OVERLAY"
fi

echo "Deployed overlay: $OVERLAY"
echo "Wait for rollout: kubectl rollout status deployment/hello-k8s-api -n hello-k8s"
echo "Port-forward API: kubectl port-forward svc/hello-k8s-api 8080:80 -n hello-k8s"
