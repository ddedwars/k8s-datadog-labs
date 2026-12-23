#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
sed 's/"port": "6380"/"port": "6379"/' redis.yaml | kubectl apply -f -
kubectl -n labs rollout status deploy/cache --timeout=180s
