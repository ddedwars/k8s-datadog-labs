#!/usr/bin/env bash
# Returns the cluster to the known-good baseline between runs.
# Usage: DD_API_KEY=<sandbox key> [DD_SITE=datadoghq.com] ./scripts/reset.sh
set -euo pipefail
cd "$(dirname "$0")/.."
: "${DD_API_KEY:?Set DD_API_KEY}"
DD_SITE="${DD_SITE:-datadoghq.com}"
CLUSTER="tse-lab-$(whoami | tr -cd 'a-z0-9-' )"

kubectl delete deploy --all -n labs --ignore-not-found
kubectl -n datadog create secret generic datadog-secret \
  --from-literal api-key="$DD_API_KEY" --dry-run=client -o yaml | kubectl apply -f -
helm upgrade datadog datadog/datadog -n datadog -f setup/values-base.yaml \
  --set datadog.site="$DD_SITE" --set datadog.clusterName="$CLUSTER"
kubectl -n datadog rollout restart ds/datadog deploy/datadog-cluster-agent
kubectl -n datadog rollout status ds/datadog --timeout=300s
echo "Baseline restored."
