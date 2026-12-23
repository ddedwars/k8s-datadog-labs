#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
kubectl apply -f checkout.yaml
kubectl -n labs rollout status deploy/checkout --timeout=180s
echo "Lab 5 deployed. Wait ~1-2 min, then investigate."
