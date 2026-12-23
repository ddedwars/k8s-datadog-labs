# Lab 5 – Facilitator solution

**Root cause:** the `tags.datadoghq.com/{env,service,version}` labels are on the **Deployment** metadata. The Agent reads tags from the **pod** (labels on `spec.template.metadata`) or from the container env vars `DD_ENV`/`DD_SERVICE`/`DD_VERSION`. The Deployment's labels never reach the pods.

**Layer:** 6 – Shape.

## Hint ladder
1. Container metrics exist under `kube_deployment:checkout`, so collection works. What is missing is *tags*.
2. Ask the Agent what tags it assigns: `agent tagger-list` (filter on the pod/container).
3. Compare labels on the Deployment vs on the pod.

## Commands
```bash
source scripts/lib.sh
POD=$(first_pod labs app=checkout)
agent_cmd labs $POD tagger-list | grep -A25 "$POD" | head -60
kubectl -n labs get deploy checkout -o jsonpath='{.metadata.labels}{"\n"}'
kubectl -n labs get pod $POD   -o jsonpath='{.metadata.labels}{"\n"}'
```
Expected: `kube_deployment`, `kube_namespace`, `image_name`, … present; `env`, `service`, `version` absent. Pod labels lack the `tags.datadoghq.com/*` keys.

## Fix
`./labs/lab5-tags-dont-line-up/fix.sh` – labels on the pod template (and env vars set from those labels so APM/logs agree). Verify with `tagger-list` and in Datadog after ~1-2 min: `service:checkout env:staging version:1.4.2`.

## Teaching points
- Same rule as Lab 3: **tags do not cascade from workloads to pods**; they *do* cascade from the namespace.
- Unified Service Tagging has two halves: pod labels (for infra data) and `DD_ENV`/`DD_SERVICE`/`DD_VERSION` in the container (for traces/custom metrics). The Admission Controller can inject env vars for pods created after it is running.
- Cardinality: `container_id` / `display_container_name` are high; most `kube_*` tags are low; label-as-tag settings can multiply custom metric series.
- To tag from arbitrary labels/annotations use `kubernetesResourcesLabelsAsTags` / `kubernetesResourcesAnnotationsAsTags`.
