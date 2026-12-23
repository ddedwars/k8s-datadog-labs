#!/usr/bin/env bash
# Turns kubelet TLS verification on. kind's kubelet serves a self-signed certificate, so the new Agent pod cannot
# reach the kubelet, cannot determine its hostname and crash-loops. The DaemonSet rollout stalls after the first pod.
set -euo pipefail
helm upgrade datadog datadog/datadog -n datadog --reuse-values --set datadog.kubelet.tlsVerify=true
echo "Giving the rollout 60s to start (it is expected NOT to finish)..."
kubectl -n datadog rollout status ds/datadog --timeout=60s || true
echo
kubectl -n datadog get pods -o wide
echo
echo "Lab 2 is broken. Investigate."
