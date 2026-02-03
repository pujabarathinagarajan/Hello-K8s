#!/usr/bin/env bash
# Create a local Kubernetes cluster (Kind, minikube, or k3d).
# Usage: ./create-cluster.sh [cluster-a|cluster-b] [kind|minikube|k3d]

set -e
CLUSTER_NAME="${1:-cluster-a}"
DRIVER="${2:-kind}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

case "$DRIVER" in
  kind)
    kind create cluster --name "$CLUSTER_NAME" --wait 2m || true
    kubectl config use-context "kind-$CLUSTER_NAME"
    ;;
  minikube)
    minikube start --profile "$CLUSTER_NAME" || true
    kubectl config use-context "$CLUSTER_NAME"
    ;;
  k3d)
    k3d cluster create "$CLUSTER_NAME" --wait || true
    kubectl config use-context "k3d-$CLUSTER_NAME"
    ;;
  *)
    echo "Usage: $0 [cluster-a|cluster-b] [kind|minikube|k3d]"
    exit 1
    ;;
esac

echo "Cluster $CLUSTER_NAME ($DRIVER) ready. Run: ./scripts/deploy.sh $CLUSTER_NAME"
