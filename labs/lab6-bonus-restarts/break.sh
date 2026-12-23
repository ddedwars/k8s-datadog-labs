#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
kubectl apply -f memhog.yaml
echo "Lab 6 deployed. The pod will start restarting within a minute."
