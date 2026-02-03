#!/usr/bin/env bash
# Delete a local Kubernetes cluster.
# Usage: ./delete-cluster.sh [cluster-a|cluster-b] [kind|minikube|k3d]

set -e
CLUSTER_NAME="${1:-cluster-a}"
DRIVER="${2:-kind}"

case "$DRIVER" in
  kind)
    kind delete cluster --name "$CLUSTER_NAME" 2>/dev/null || true
    ;;
  minikube)
    minikube delete --profile "$CLUSTER_NAME" 2>/dev/null || true
    ;;
  k3d)
    k3d cluster delete "$CLUSTER_NAME" 2>/dev/null || true
    ;;
  *)
    echo "Usage: $0 [cluster-a|cluster-b] [kind|minikube|k3d]"
    exit 1
    ;;
esac

echo "Cluster $CLUSTER_NAME deleted."
