# Helpers sourced by lab scripts and usable interactively: source scripts/lib.sh
# The Agent that matters is the one on the SAME node as the workload.

# agent_pod_for <namespace> <pod>  -> prints the name of the Node Agent pod on that pod's node
agent_pod_for() {
  local ns="$1" pod="$2" node
  node=$(kubectl -n "$ns" get pod "$pod" -o jsonpath='{.spec.nodeName}')
  kubectl -n datadog get pods -l app=datadog --field-selector "spec.nodeName=$node" \
    -o jsonpath='{.items[0].metadata.name}'
}

# agent_cmd <namespace> <pod> <agent args...>  -> runs `agent <args>` in the right Node Agent pod
agent_cmd() {
  local ns="$1" pod="$2"; shift 2
  kubectl -n datadog exec "$(agent_pod_for "$ns" "$pod")" -c agent -- agent "$@"
}

# first_pod <namespace> <label-selector>
first_pod() { kubectl -n "$1" get pods -l "$2" -o jsonpath='{.items[0].metadata.name}'; }

# cluster_agent_cmd <agent args...>
cluster_agent_cmd() {
  kubectl -n datadog exec deploy/datadog-cluster-agent -- agent "$@"
}
