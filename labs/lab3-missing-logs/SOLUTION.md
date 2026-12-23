# Lab 3 – Facilitator solution

**Root causes (two):**
1. `shop-api`: the `ad.datadoghq.com/api.logs` annotation is on the **Deployment** metadata. The Agent reads **pods**; Deployment annotations do not propagate to pods.
2. `shop-worker`: the annotation is on the pod template but is keyed `ad.datadoghq.com/worker.logs` while the container is named `processor`. Autodiscovery matches the container name, so nothing matches.

**Layer:** 4 – Selection (the Agent was never told to collect these containers).

## Hint ladder
1. Logs are enabled for the whole Agent (otherwise `shop-web` would be missing too). What decides *per container* whether logs are collected?
2. `agent status` → Logs Agent → Integrations: which containers are listed?
3. `agent configcheck`: compare the log config shown for `shop-web` with the others. Then inspect the *pod* (not the Deployment) with `kubectl get pod <pod> -o yaml | grep -A3 annotations`.
4. Compare the annotation key's container name with `kubectl get pod -o jsonpath='{.spec.containers[*].name}'`.

## Commands (plain `kubectl`)

Not yet run end to end on a real cluster: verify before sharing.

**1. What is running, and where?**
```bash
kubectl -n labs get pods -o wide
```
```bash
kubectl -n datadog get pods -l app=datadog -o wide
```
The Agent that collects a pod's logs is the one on the **same node** (compare the `NODE` columns).

**2. Which containers does the Agent collect?** Replace `<agent-pod>` with the Agent pod on the node of the app pod.
```bash
kubectl -n datadog exec <agent-pod> -c agent -- agent status
```
Look at the `Logs Agent` section, under `Integrations`: `labs/shop-web` is listed; `shop-api` and `shop-worker` are not.

**3. What does Autodiscovery see?**
```bash
kubectl -n datadog exec <agent-pod> -c agent -- agent configcheck
```
Only `shop-web` has a log config.

**4. Annotations on the Pods (what the Agent reads)**
```bash
kubectl -n labs describe pod -l app=shop-api | grep -A3 Annotations
```
Empty for `shop-api`.
```bash
kubectl -n labs describe pod -l app=shop-worker | grep -E -A3 "Annotations|^  [a-z-]+:$"
```
The annotation key says `worker`, but the container is named `processor`. To list only the container names:
```bash
kubectl -n labs get pods -l app=shop-worker -o jsonpath='{.items[0].spec.containers[*].name}'
```

**5. Annotation on the Deployment (the wrong place)**
```bash
kubectl -n labs describe deploy shop-api | grep -A3 Annotations
```
The `ad.datadoghq.com/api.logs` annotation is here. It must be under `spec.template.metadata.annotations`.

**6. See what the Agent sends (Ctrl+C to stop)**
```bash
kubectl -n datadog exec <agent-pod> -c agent -- agent stream-logs
```

<details>
<summary>Optional shortcut with <code>scripts/lib.sh</code> (lab cluster only)</summary>

```bash
source scripts/lib.sh
WEB=$(first_pod labs app=shop-web)
agent_cmd labs $WEB status
agent_cmd labs $WEB configcheck
```
It finds the Agent on the same node for you.
</details>

## Fix
`./labs/lab3-missing-logs/fix.sh` – moves the annotation to `spec.template.metadata` for `shop-api` and renames the key to `processor` for `shop-worker`. Pods are recreated; logs appear within ~1 min.

## Teaching points
- Two ways to get logs: `containerCollectAll: true` (everything, tagged by image name) or per-container Autodiscovery. Say which one the customer wants.
- Annotation placement (pod template) and container name are the top two causes of "some logs missing".
- Exclusion rules (`DD_CONTAINER_EXCLUDE*`) are the third; check them if annotations look right.
- The Agent that collects the logs is the one on the same node: use `agent_cmd`.
