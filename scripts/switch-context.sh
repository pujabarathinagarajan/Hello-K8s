#!/usr/bin/env bash
# Switch kubectl context (cluster).
# Usage: ./switch-context.sh [context-name]
# List:  ./switch-context.sh

set -e
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ -z "$1" ]; then
  echo "Current context: $(kubectl config current-context 2>/dev/null || echo 'none')"
  echo ""
  echo "Available contexts:"
  kubectl config get-contexts
  exit 0
fi

kubectl config use-context "$1"
echo "Switched to context: $1"
