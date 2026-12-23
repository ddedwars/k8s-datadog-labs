#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
kubectl apply -f checkout-fixed.yaml
kubectl -n labs rollout status deploy/checkout --timeout=180s
