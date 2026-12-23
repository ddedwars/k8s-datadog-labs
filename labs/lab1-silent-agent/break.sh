#!/usr/bin/env bash
# Replaces the API key with a syntactically valid but wrong one, then restarts the Agent.
set -euo pipefail
kubectl -n datadog create secret generic datadog-secret \
  --from-literal api-key="00000000000000000000000000000000" --dry-run=client -o yaml | kubectl apply -f -
kubectl -n datadog rollout restart ds/datadog
kubectl -n datadog rollout restart deploy/datadog-cluster-agent
kubectl -n datadog rollout status ds/datadog --timeout=300s
echo "Lab 1 is broken. Pods are Running - go investigate."
