# Lab 4 – Facilitator solution

**Root cause:** the check config points at port `6380`; Redis listens on `6379`. The annotation is correctly placed and the container name (`redis`) matches, so the check **is scheduled** but fails every run with connection refused.

**Layer:** 5 – Collection.

## Hint ladder
1. Does `agent configcheck` list a `redisdb` config for this pod's container ID? (Selection)
2. In `agent status` → Collector → Running Checks, what does `redisdb` say?
3. Resolve the pod IP and test the port from inside the Agent container.

## Commands
```bash
source scripts/lib.sh
POD=$(first_pod labs app=cache)
agent_cmd labs $POD configcheck | grep -B3 -A12 redisdb
agent_cmd labs $POD status | grep -A15 "redisdb"
agent_cmd labs $POD check redisdb | tail -30

IP=$(kubectl -n labs get pod $POD -o jsonpath='{.status.podIP}')
AGENT=$(agent_pod_for labs $POD)
kubectl -n datadog exec $AGENT -c agent -- sh -c "timeout 3 bash -c '</dev/tcp/$IP/6380' && echo open || echo 6380 closed"
kubectl -n datadog exec $AGENT -c agent -- sh -c "timeout 3 bash -c '</dev/tcp/$IP/6379' && echo 6379 open"
```
Expected: `redisdb` shows an instance error (connection refused on 6380); 6379 is open.

## Fix
`./labs/lab4-redis-metrics-gone/fix.sh` (port → 6379). Metrics `redis.*` appear in ~1-2 min.

## Teaching points
- Distinguish **not scheduled** (configcheck empty → placement/name) from **failing** (configcheck present, status shows errors → endpoint/auth/network).
- `%%host%%` resolves to the pod IP; `%%port%%` could replace a hard-coded port.
- Auth failures show similarly in status; ask for how the password is provided (env var / secret / template variables).
- Support asks for cURL/`nc` output from inside the Agent container for endpoint problems; this is that evidence.
