#!/usr/bin/env bash
# Remove Hello K8s from the current cluster (delete namespace or kustomize delete).
# Usage: ./undeploy.sh [cluster-a|cluster-b|dev|prod|base]

set -e
OVERLAY="${1:-cluster-a}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
K8S_DIR="$REPO_ROOT/k8s"

if [ "$OVERLAY" = "base" ]; then
  kubectl delete -k "$K8S_DIR/base" --ignore-not-found --wait=false
else
  kubectl delete -k "$K8S_DIR/overlays/$OVERLAY" --ignore-not-found --wait=false
fi

echo "Undeployed overlay: $OVERLAY"
