# Lab 6 (bonus) – "My pod keeps restarting"  (~10 min)

**Customer says:** "The `memhog` pod restarts every few seconds. Logs look fine right until it dies. Can Datadog tell us why?"

## Setup
```bash
./labs/lab6-bonus-restarts/break.sh
```

## Your job – use the Datadog UI first
1. Find the pod in **Kubernetes Explorer** / **Containers**. What do the restart count and last state say?
2. Graph the container's memory usage against its memory limit (look for `kubernetes.memory.usage` and `kubernetes.memory.limits`).
3. Confirm with `kubectl describe pod`, then recommend a fix and apply it.
