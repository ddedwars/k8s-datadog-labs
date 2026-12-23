# Kubernetes troubleshooting with Datadog – TSE labs

Hands-on labs for the "Containers troubleshooting with Datadog" TSE session (~55 min of labs in a 2h session).
Each lab deploys a deliberately broken setup on a local **kind** cluster with the Datadog Agent installed via Helm.
Participants get the customer's symptom, diagnose with `agent status` / `configcheck` / `tagger-list` / `stream-logs`
and the Datadog UI, fix it, and verify.

## Prerequisites
- Docker (Desktop or engine), [kind](https://kind.sigs.k8s.io/), `kubectl`, `helm`
- ~8 GB free RAM (3 kind nodes)
- A Datadog **sandbox** org API key. Never use a customer or production key.

### How to get each one

**macOS (Homebrew + Colima, no Docker Desktop needed)**
```bash
brew install colima docker kind kubectl helm
colima start --cpu 4 --memory 8 --disk 60   # 8 GB is needed for 3 kind nodes
docker context use colima                    # usually already set by colima start
```
Colima already running with less memory: `colima stop && colima start --cpu 4 --memory 8`.
Docker Desktop also works: `brew install --cask docker`, open it once, then `brew install kind kubectl helm`.

**Linux**
```bash
# Docker engine: https://docs.docker.com/engine/install/  (then: sudo usermod -aG docker $USER, re-login)
curl -Lo ./kind https://kind.sigs.k8s.io/dl/v0.24.0/kind-linux-amd64 && chmod +x kind && sudo mv kind /usr/local/bin/
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl" && sudo install kubectl /usr/local/bin/
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash
```

**Windows**: install Docker Desktop (WSL2 backend), then in PowerShell: `winget install Kubernetes.kind Kubernetes.kubectl Helm.Helm`.

**Verify**
```bash
docker info >/dev/null && echo "docker ok"
kind version && kubectl version --client && helm version --short
```
With Docker Desktop, set Resources > Memory to at least 8 GB. With Colima, use `--memory 8`.

**Sandbox API key**
1. Ask your team for access to a Datadog sandbox org (or use your own trial org). Never a customer or production org.
2. In that org: Organization Settings > API Keys > New Key. Name it `tse-lab-<your user>`.
3. Copy the value once and export it: `export DD_API_KEY=<key>`. Do not commit it or paste it into tickets.
4. Check the org's site (the URL, e.g. `app.datadoghq.com` = `datadoghq.com`, `us5.datadoghq.com`, `datadoghq.eu`) and set `DD_SITE` to match.

## Quick start
```bash
export DD_API_KEY=<sandbox api key>
export DD_SITE=datadoghq.com        # change if your sandbox lives on another site
./setup/up.sh                       # kind cluster + Datadog baseline (cluster name: tse-lab-<your user>)
source scripts/lib.sh               # helpers: agent_cmd, agent_pod_for, first_pod, cluster_agent_cmd
```
In Datadog, filter on `kube_cluster_name:tse-lab-<your user>`.

### What gets installed
- 3 kind nodes: 1 control-plane (tainted `NoSchedule`, so no Agent there) and 2 workers. `kubectl get ds -n datadog` shows `DESIRED 2`.
- The `datadog/datadog` Helm chart (release `datadog`). Helm owns the Node Agent DaemonSet and the Cluster Agent (`managed-by: Helm`). Config lives in `setup/values-base.yaml`; see it live with `helm get values datadog -n datadog`.
- No Datadog Operator. Recent versions of the chart deploy it by default (`datadog.operator.enabled: true`) even though it manages nothing, so `values-base.yaml` sets it to `false`. Pods in `datadog`: the Node Agent per worker and the Cluster Agent.
- Already have a cluster from an earlier run? Remove the idle operator in place: `helm upgrade datadog datadog/datadog -n datadog --reuse-values --set datadog.operator.enabled=false`.

## Labs (run in order; fix each before starting the next)
| # | Lab | Layer | Time |
|---|-----|-------|------|
| 1 | Silent Agent (invalid API key) | Intake | 10 min |
| 2 | Agent pod restarting after a Helm change (kubelet TLS) | Node access | 10 min |
| 3 | Missing logs (annotation placement + container name) | Selection | 12 min |
| 4 | Redis metrics gone (wrong port in Autodiscovery) | Collection | 10 min |
| 5 | Tags don't line up (Unified Service Tagging labels) | Shape | 10 min |
| 6 | Bonus: restarts (OOMKilled) | Datadog UI | 10 min |

Each lab folder has: `README.md` (participants), `break.sh` (creates the problem), `SOLUTION.md` (facilitator: root cause, hint ladder, commands, teaching points), `fix.sh` (reference fix).
Participants should not open `break.sh` or `SOLUTION.md` before diagnosing. Share only `README.md`.

## Reset / teardown
```bash
./scripts/reset.sh     # back to the known-good baseline
./setup/down.sh        # delete the kind cluster
```

## Method used in every lab
1. Deployment → 2. Intake → 3. Node access → 4. Selection → 5. Collection → 6. Shape → 7. Cluster level
(see the study guide for the command that answers each layer).

## Facilitator notes
- Do a full dry run first: exact error wording depends on the Agent and Helm chart version.
- Labs 1 and 2 break the whole Agent; participants who skip a fix will see no data in later labs. Use `scripts/reset.sh` to recover.
- If time is short: run Labs 1-2 as a live demo and let participants do 3-5.
- Debrief each lab with: which layer failed, which command proved it, what would you tell the customer.
