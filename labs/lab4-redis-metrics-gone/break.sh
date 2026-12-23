#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
kubectl apply -f redis.yaml
kubectl -n labs rollout status deploy/cache --timeout=180s
echo "Lab 4 deployed. Wait ~1-2 min, then investigate."
