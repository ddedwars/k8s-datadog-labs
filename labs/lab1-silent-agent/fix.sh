#!/usr/bin/env bash
# Facilitator reset / reference fix. Usage: DD_API_KEY=<sandbox key> ./fix.sh
set -euo pipefail
: "${DD_API_KEY:?Set DD_API_KEY}"
kubectl -n datadog create secret generic datadog-secret \
  --from-literal api-key="$DD_API_KEY" --dry-run=client -o yaml | kubectl apply -f -
kubectl -n datadog rollout restart ds/datadog
kubectl -n datadog rollout restart deploy/datadog-cluster-agent
kubectl -n datadog rollout status ds/datadog --timeout=300s
