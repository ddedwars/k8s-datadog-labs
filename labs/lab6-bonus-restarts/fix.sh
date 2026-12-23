#!/usr/bin/env bash
set -euo pipefail
kubectl -n labs set resources deploy/memhog --limits=memory=256Mi --requests=memory=200Mi
kubectl -n labs rollout status deploy/memhog --timeout=180s
