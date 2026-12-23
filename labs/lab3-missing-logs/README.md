# Lab 3 – Missing logs  (~12 min)

**Customer says:** "Logs from `shop-web` show up in Datadog. Logs from `shop-api` and `shop-worker` don't. Same cluster, same Agent."

## Setup
```bash
./labs/lab3-missing-logs/break.sh
kubectl -n labs get pods
```
Note: the baseline Agent runs with `containerCollectAll: false`, so each container must opt in.

## Your job
1. Confirm in Datadog: `kube_namespace:labs` logs for each of the three services.
2. Use the Agent (not the manifests first!) to see which containers it is collecting and why.
3. Compare the working service to each broken one. Find **both** root causes and fix them.

## How to fix it like a customer would
Work on a copy of the manifest, review the change, then apply it. Do not open `fixed-apps.yaml`: it has the answer.
```bash
cp apps.yaml ~/my-apps.yaml
nano ~/my-apps.yaml                # fix the manifest
kubectl diff -f ~/my-apps.yaml     # what would change in the cluster
kubectl apply -f ~/my-apps.yaml
kubectl -n labs rollout status deploy/shop-api
kubectl -n labs rollout status deploy/shop-worker
```
Pods are recreated after the change and may land on another node, so find the Agent on the new pod's node (`kubectl -n labs get pods -o wide`, `kubectl -n datadog get pods -o wide`) before checking `configcheck`.
