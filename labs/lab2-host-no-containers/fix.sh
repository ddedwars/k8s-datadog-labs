#!/usr/bin/env bash
set -euo pipefail
helm upgrade datadog datadog/datadog -n datadog --reuse-values --set datadog.kubelet.tlsVerify=false
kubectl -n datadog rollout status ds/datadog --timeout=300s
