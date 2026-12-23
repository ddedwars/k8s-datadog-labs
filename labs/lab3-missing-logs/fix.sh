#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
kubectl apply -f fixed-apps.yaml
kubectl -n labs rollout status deploy/shop-api --timeout=180s
kubectl -n labs rollout status deploy/shop-worker --timeout=180s
