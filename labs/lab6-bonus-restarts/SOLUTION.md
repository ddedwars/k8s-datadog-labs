# Lab 6 – Facilitator solution

**Root cause:** the workload allocates ~150 MB but the container memory limit is 100 Mi. The kernel OOM-kills it (exit code 137, reason `OOMKilled`), the kubelet restarts it, and `CrashLoopBackOff` follows. The app never logs an error because it is killed, not failing gracefully.

## Hint ladder
1. Look at the restart count and last terminated reason in Kubernetes Explorer / Containers.
2. Graph memory usage with the limit as a second line.
3. `kubectl describe pod` → Last State.

## Commands
```bash
kubectl -n labs get pods -l app=memhog -w
kubectl -n labs describe pod -l app=memhog | grep -A8 "Last State"
```
In Datadog: Kubernetes Explorer → Pods → filter `kube_deployment:memhog`; metrics `kubernetes.memory.usage`, `kubernetes.memory.limits`, `kubernetes.containers.restarts`.

## Fix
`./labs/lab6-bonus-restarts/fix.sh` (limit 256 Mi). In real tickets also ask whether it is a leak or an under-sized limit (memory trend before each kill).

## Teaching points
- Memory limit exceeded ⇒ kill. CPU limit exceeded ⇒ throttle (latency, not restarts).
- Restarts increment the log file (`0.log` → `1.log`) and the container ID changes; the Agent follows this automatically.
- Datadog can alert on restart counts and show terminated reasons; build a monitor on restarts per `kube_deployment`.
