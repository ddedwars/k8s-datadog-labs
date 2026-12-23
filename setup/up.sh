#!/usr/bin/env bash
# Creates the kind cluster and installs the Datadog Agent baseline.
# Usage: DD_API_KEY=<sandbox key> [DD_SITE=datadoghq.com] ./setup/up.sh
set -euo pipefail
cd "$(dirname "$0")/.."

: "${DD_API_KEY:?Set DD_API_KEY to a key from your Datadog SANDBOX org (never a customer key)}"
DD_SITE="${DD_SITE:-datadoghq.com}"
CLUSTER="tse-lab-$(whoami | tr -cd 'a-z0-9-' )"

for bin in kind kubectl helm docker; do
  command -v "$bin" >/dev/null || { echo "Missing prerequisite: $bin"; exit 1; }
done

if ! kind get clusters | grep -qx "$CLUSTER"; then
  kind create cluster --name "$CLUSTER" --config setup/kind-config.yaml
fi
kubectl config use-context "kind-$CLUSTER"

kubectl create namespace datadog --dry-run=client -o yaml | kubectl apply -f -
kubectl create namespace labs    --dry-run=client -o yaml | kubectl apply -f -
kubectl -n datadog create secret generic datadog-secret \
  --from-literal api-key="$DD_API_KEY" --dry-run=client -o yaml | kubectl apply -f -

helm repo add datadog https://helm.datadoghq.com >/dev/null 2>&1 || true
helm repo update >/dev/null

helm upgrade --install datadog datadog/datadog -n datadog \
  -f setup/values-base.yaml \
  --set datadog.site="$DD_SITE" \
  --set datadog.clusterName="$CLUSTER"

echo "Waiting for the Agent DaemonSet and Cluster Agent..."
kubectl -n datadog rollout status ds/datadog --timeout=300s
kubectl -n datadog rollout status deploy/datadog-cluster-agent --timeout=300s

echo
echo "Baseline ready. In Datadog, filter by kube_cluster_name:$CLUSTER"
echo "Next: cd labs/lab1-silent-agent && cat README.md"
