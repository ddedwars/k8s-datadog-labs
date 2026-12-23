# Lab 2 – Facilitator solution

**Root cause:** `datadog.kubelet.tlsVerify=true`. The Agent connects to the kubelet over HTTPS; kind's kubelet certificate is self-signed, so the connection check fails.

**What actually happens (verified on a real run, Agent 7.86.1, chart 3.286.1):**
- The new Agent pod on the first node crash-loops: `agent` container exit code 255, `agent-data-plane` exit 1, pod `2/4 CrashLoopBackOff`. The `trace-agent` and `system-probe` containers stay up.
- The DaemonSet rolling update never gets past the first pod, so the other node keeps its old, healthy Agent. `helm upgrade` succeeds but `rollout status` times out.
- The last log line is a consequence, not the cause. Last line: `Error while getting hostname, exiting: unable to reliably determine the host name`. Earlier line, the real cause: `Impossible to reach Kubelet through HTTPS, trying to fallback to HTTP err=Kubelet connection check failed`. Without the kubelet, the Agent cannot determine its hostname and exits.

**Layer:** 3 – Node access. The Agent cannot read the kubelet. (The pod symptom looks like layer 1, which is why people look in the wrong place.)

> Exact wording varies with Agent and chart versions. Dry-run once before the session.

## Hint ladder
1. Which pod is unhealthy, and on which node? Why does the rollout stop after one pod? (`kubectl get pods -n datadog -o wide`, `kubectl rollout status ds/datadog -n datadog`)
2. Read the logs of the crashed container, not the current one: `--previous`.
3. Read from the top of the log, not the bottom. Search for `WARN` and `kubelet`. What does the first kubelet-related warning say?

## Commands
```bash
kubectl get pods -n datadog -o wide
kubectl describe pod <crashing-pod> -n datadog | tail -25
kubectl logs <crashing-pod> -n datadog -c agent --previous | grep -iE "kubelet|hostname|x509|ERROR"
helm get values datadog -n datadog -a | grep -B1 -A2 -i kubelet
```

## Fix
`./labs/lab2-host-no-containers/fix.sh` (sets `datadog.kubelet.tlsVerify=false`; the DaemonSet then replaces the crashing pod).
Production alternative: make the kubelet certificate valid for what the Agent connects to, or point `datadog.kubelet.host` / `hostCAPath` appropriately.

## Teaching points
- Read the first relevant warning, not the last line. The final error (hostname) hides the real cause (kubelet TLS).
- Two nodes, two outcomes: the old Agent on the second node keeps working until the rollout reaches it. A stalled rollout protects the cluster but leaves a mixed state; always compare pod ages.
- Official doc: "Cannot connect to the Kubelet" – TLS verification is on by default and is the most common cause. Equivalent env var: `DD_KUBELET_TLS_VERIFY`.
- Disabling verification is fine for dev clusters like kind; for customers, prefer fixing certificates and mention the security trade-off.
- Managed control planes (EKS/GKE/AKS) hide apiserver/etcd/scheduler/controller-manager checks; that is a *different* "missing data" and expected.
