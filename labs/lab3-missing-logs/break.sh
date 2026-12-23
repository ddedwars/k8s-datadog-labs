#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
kubectl apply -f apps.yaml
for d in shop-web shop-api shop-worker; do
  kubectl -n labs rollout status deploy/$d --timeout=180s
done
echo "Lab 3 deployed. Wait ~1 min for logs to arrive, then investigate."
