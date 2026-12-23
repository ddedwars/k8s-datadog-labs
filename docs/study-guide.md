# Kubernetes Troubleshooting with Datadog – TSE Study Guide

Author: Edwars Rodriguez. Snapshot of the Claude Doc "Kubernetes Troubleshooting with Datadog – TSE Study Guide" exported on 2026-12-22. The Doc is the source of truth; this copy is for working in the repo.

A ~2h session that teaches TSEs to find the broken layer fast when a customer says "my Kubernetes data is missing or wrong in Datadog".

## Session plan

| Block | Time | Content |
| --- | --- | --- |
| Concepts | 45 min | Kubernetes refresher, Agent architecture, data flows, Autodiscovery and tags |
| Method | 10 min | Layered troubleshooting, the five commands that solve 80% of cases |
| Labs | 55 min | Five broken scenarios on a local kind cluster, about 10 min each plus debrief |
| Q&A | 10 min | Open doubts, edge cases from real tickets |

## Lab prerequisites

- Docker (Desktop or another container runtime such as Colima), `kind`, `kubectl`, `helm`
- A Datadog sandbox org with an API key (never a customer or production key)
- 8 GB RAM free for a three-node kind cluster (one control-plane, two workers)

**How to get each one**

| Platform | Install |
| --- | --- |
| macOS | `brew install colima docker kind kubectl helm`, then `colima start --cpu 4 --memory 8 --disk 60` (Docker Desktop also works: `brew install --cask docker`) |
| Linux | Docker engine from docs.docker.com/engine/install (then `sudo usermod -aG docker $USER` and re-login); kind, kubectl and helm from their release pages or the Helm `get-helm-3` script |
| Windows | Docker Desktop (WSL2 backend), then in PowerShell: `winget install Kubernetes.kind Kubernetes.kubectl Helm.Helm` |

With Docker Desktop, set Resources > Memory to at least 8 GB; with Colima, use `--memory 8`. Verify with `docker info`, `kind version`, `kubectl version --client` and `helm version --short`.

**Sandbox API key**

1. Get access to a Datadog sandbox org (ask your team, or use your own trial org). Never a customer or production org.
2. Organization Settings > API Keys > New Key, named `tse-lab-<your user>`.
3. Copy the value once and run `export DD_API_KEY=<key>`. Do not commit it or paste it into tickets. With 1Password: `export DD_API_KEY=$(op read "op://<vault>/DD_API_KEY/credential")`.
4. Set `DD_SITE` to the org's site (`app.datadoghq.com` = `datadoghq.com`, `us5.datadoghq.com`, `datadoghq.eu`).

The full command list is in the lab repo README. The lab repo (setup script, broken manifests, facilitator solutions) accompanies this guide; the section "Lab scenarios" maps each scenario to the concepts it exercises.

## Kubernetes refresher: what the Agent actually observes

The Agent does not "talk to your app"; it reads what the node and the control plane already expose. Knowing each source tells you where a missing signal can break.

| Source | What it provides | Who reads it | Typical failure |
| --- | --- | --- | --- |
| Kubelet API (port 10250) | Pod list, container specs, pod status, resource usage summary | Node Agent | TLS verification fails, RBAC denies, wrong host address |
| Container runtime (containerd socket) | Container IDs, state, image data, runtime metrics | Node Agent | Socket not mounted, wrong path |
| cgroups and /proc on the node | CPU, memory, I/O per container | Node Agent | Host paths not mounted into the Agent pod |
| /var/log/pods on the node | stdout/stderr of every container, one folder per pod and container | Node Agent (Logs Agent) | Path not mounted, container not selected for collection |
| Kubernetes API server | Deployments, events, services, node and cluster state | Cluster Agent | RBAC, leader election, API throttling |
| Pod annotations and labels | Autodiscovery configs, Unified Service Tagging | Node Agent, Cluster Agent | Set on the Deployment instead of the pod template, wrong container name |

### Concepts worth stating precisely

- A pod is the scheduling unit; a container is the observed unit. Most Datadog container metrics (`container.*`) are per container, `kubernetes.*` metrics mostly per pod or container from the kubelet.
- Deployment labels and annotations do not propagate to pods. Only the pod template metadata reaches the pod, and the Agent reads the pod. This single fact causes a large share of tagging and Autodiscovery tickets.
- A restarted container keeps its pod but gets a new container ID, and its log file increments (`0.log` becomes `1.log`).
- CPU limits throttle; memory limits kill. A container over its memory limit ends as `OOMKilled` (exit code 137), which shows up as restarts, not as a gradual slowdown.
- Managed control planes (EKS, GKE, AKS) hide the API server, scheduler, controller manager and etcd, so those checks cannot run there.

## Datadog on Kubernetes architecture

Diagram in the Doc: Node Agents read the node; the Cluster Agent reads the API server.

- **Datadog:** metrics, logs, traces, events, Kubernetes Explorer and Containers pages.
- **Node Agent (DaemonSet, one per node):** core agent (metrics, logs and checks) and trace-agent (APM traces from apps). It reads only the node it runs on.
- **Cluster Agent (Deployment):** serves cluster metadata to Node Agents; runs cluster checks, events and HPA metrics; its admission controller injects env vars.
- **On the node:** kubelet API and container runtime socket; `/var/log/pods`, cgroups and `/proc`.
- **Kubernetes API server:** pods, deployments, services and events; RBAC and leader election apply.
- **Your application pods:** pod-template labels and annotations drive Autodiscovery and tags; stdout and stderr feed logs.

Two agents with separate jobs: the Node Agent sees one node in depth, the Cluster Agent sees the whole cluster once and shares what Node Agents cannot know alone.

| Component | Workload type | Job |
| --- | --- | --- |
| Node Agent | DaemonSet | Container and pod metrics, logs, APM and DogStatsD intake, Autodiscovery checks for pods on its node |
| Cluster Agent | Deployment | One API server watcher for the cluster; metadata to Node Agents; events; cluster checks (including `kubernetes_state_core`); external metrics for HPA; admission controller |
| Cluster check runners | Optional Deployment | Dedicated Agents that run cluster checks dispatched by the Cluster Agent, so endpoint checks do not run on every node |
| Datadog Operator or Helm chart | Install method | Generates and reconciles all of the above from one `DatadogAgent` resource or values file |
| Admission controller | Part of the Cluster Agent | Mutating webhook that injects `DD_AGENT_HOST`, Unified Service Tagging variables and tracer config into new pods; applies only to pods created after it is running |

Source: [Cluster Agent for Kubernetes](https://docs.datadoghq.com/containers/cluster_agent/).

### Lab cluster layout and the control-plane taint

The kind cluster has 3 nodes: one control-plane and two workers. The Node Agent is a DaemonSet, so it runs one pod per schedulable node. The control-plane carries the taint `node-role.kubernetes.io/control-plane:NoSchedule`, and the Datadog DaemonSet has no toleration for it, so there are 2 Agent pods, not 3. The Cluster Agent is a Deployment with one replica, on a worker.

| Node | Datadog pods | Why |
| --- | --- | --- |
| control-plane | none | NoSchedule taint, no toleration |
| worker | Node Agent (and maybe Cluster Agent) | schedulable |
| worker2 | Node Agent (and maybe Cluster Agent) | schedulable |

What it costs: control-plane components (kube-apiserver, etcd, scheduler, controller-manager) are not monitored by an Agent. To monitor them, add a toleration to the Agent (`override.nodeAgent.tolerations` in the Operator's DatadogAgent, `agents.tolerations` in Helm) and enable their integrations. On EKS, GKE and AKS the control-plane is managed and is not a node you can run an Agent on.

Troubleshooting rule: compare `kubectl get ds -n datadog` with the node count. `DESIRED` lower than the nodes you expected means a scheduling cause (taint, nodeSelector, affinity). `DESIRED` right but `READY` lower means a pod problem, so read its logs and `describe`. To investigate an app pod, use the Node Agent on the same node as that pod.

Verify in the lab: `kubectl get ds -n datadog` shows `DESIRED 2`, and `kubectl describe node <cluster>-control-plane | grep -i taint` shows the taint.

### Who manages the Agent in the lab: Helm, not the Operator

The lab installs the `datadog/datadog` Helm chart (release `datadog`, chart 3.286.1). Helm owns the Agent DaemonSet and the Cluster Agent Deployment (`app.kubernetes.io/managed-by: Helm`). Recent chart versions also deploy a `datadog-operator` pod by default (`datadog.operator.enabled: true`), even though no `DatadogAgent` or `DatadogAgentInternal` resource exists and the Operator manages nothing. The lab sets `datadog.operator.enabled: false` in `setup/values-base.yaml`, so only the Node Agents and the Cluster Agent run. Configuration lives in `setup/values-base.yaml` and `helm get values datadog -n datadog`.

Datadog's documentation recommends the Operator for new installs and keeps Helm supported, so customers use both. Before reading any config, find out which one manages the Agent: `helm list -A`, `kubectl get datadogagent -A`, and `kubectl get ds <name> -n <ns> -o jsonpath='{.metadata.labels}'` (look at `managed-by`). A change to a Helm-managed Agent goes in values and `helm upgrade`; a change to an Operator-managed Agent goes in the `DatadogAgent` resource.

## Data flows per signal

Each signal has its own path from the cluster to Datadog, so each has its own place to break. Find the signal in the table, then verify the first hop.

| Signal | Source on the node | Collected by | How it gets to Datadog | First thing to verify |
| --- | --- | --- | --- | --- |
| Container and pod metrics | Kubelet API, container runtime, cgroups | Node Agent core (kubelet and container checks) | Agent forwarder over HTTPS | `agent status`: kubelet check without errors |
| Integration metrics (redis, nginx, ...) | The app's own endpoint | Node Agent check, scheduled by Autodiscovery | Forwarder | `agent configcheck`, then Running Checks in `agent status` |
| Cluster state metrics (`kubernetes_state.*`) | Kubernetes API server | Cluster Agent (cluster check, KSM core) | Cluster Agent or a runner, then forwarder | Cluster Agent `agent status`, leader election |
| Container logs | `/var/log/pods/<ns_pod_uid>/<container>/N.log` | Node Agent Logs Agent (file tailing) | Logs intake over HTTPS (compressed) | `agent status` Logs Agent section, then `agent stream-logs` |
| APM traces | Your app's tracer | Node Agent trace-agent on port 8126 (TCP) or a Unix socket | Trace intake | App tracer startup log shows the right agent URL; `DD_AGENT_HOST` or socket injected |
| Custom metrics (DogStatsD) | Your app's StatsD client | Node Agent DogStatsD on port 8125 (UDP) or a Unix socket | Forwarder | Client points at the node's Agent, not a pod IP |
| Events | Kubernetes API server | Cluster Agent (needs leader election) | Forwarder | `DD_COLLECT_KUBERNETES_EVENTS` and `DD_LEADER_ELECTION` true, RBAC allows watching events |
| Live Containers and Kubernetes Explorer | Pod list, API server | Node Agent process-agent, Cluster Agent orchestrator collection | Orchestrator intake | Enabled by default in Helm and Operator; check Explorer toggles if empty |

### APM connectivity modes

Apps need a route to the Agent on their own node. Three options: inject the node IP into `DD_AGENT_HOST` (hostPort 8126, or `hostNetwork` if the CNI lacks hostPort), a Unix domain socket via a mounted volume, or the Cluster Agent admission controller doing either automatically (modes `hostip`, `service`, `socket`, `csi`). Network policies commonly block the TCP route.

Sources: [Kubernetes APM](https://docs.datadoghq.com/containers/kubernetes/apm/), [Admission controller](https://docs.datadoghq.com/containers/cluster_agent/admission_controller/), [Log collection troubleshooting](https://docs.datadoghq.com/containers/troubleshooting/log-collection/), [Cluster Agent troubleshooting](https://docs.datadoghq.com/containers/troubleshooting/cluster-agent/).

## Autodiscovery, tagging and Unified Service Tagging

Autodiscovery turns pod metadata into running checks and log collectors; tags turn raw telemetry into something you can filter. Both depend on the Agent reading the right object.

### Autodiscovery

The Node Agent watches pods on its own node. For each container it matches a configuration from annotations, a local config file, or Cluster Agent dispatch, and resolves template variables such as `%%host%%` and `%%port%%`.

```yaml
# On the POD TEMPLATE (spec.template.metadata), not on the Deployment
annotations:
  ad.datadoghq.com/redis.checks: |
    {"redisdb": {"instances": [{"host": "%%host%%", "port": "6379"}]}}
  ad.datadoghq.com/redis.logs: '[{"source":"redis","service":"cache"}]'
```

The string after `ad.datadoghq.com/` is the container name from the pod spec, not the pod, Deployment or image name. A mismatch silently produces nothing.

Log collection has its own gate: logs must be enabled, and a container is collected only if `containerCollectAll` is on or the container has a logs configuration. Exclusion rules (`DD_CONTAINER_EXCLUDE`) apply on top.

### Tags

- Out-of-the-box tags come from the pod spec and status: `kube_namespace`, `kube_deployment`, `kube_container_name`, `pod_name`, `image_name`, `short_image`, `image_tag`, `pod_phase`.
- `kube_cluster_name` comes from `DD_CLUSTER_NAME` or the cloud integration; without it, multi-cluster filtering breaks.
- Unified Service Tagging adds `env`, `service` and `version` from pod labels `tags.datadoghq.com/env|service|version`, or from `DD_ENV`, `DD_SERVICE`, `DD_VERSION` in the container.
- Custom tags: the `ad.datadoghq.com/tags` annotation, or `kubernetesResourcesLabelsAsTags` and `kubernetesResourcesAnnotationsAsTags` in the Agent config.
- Tags do not cascade from a workload to its pods, but they do cascade from the namespace to pods and containers.

### Cardinality

Tag cardinality is decided before ingestion. `container_id` and `display_container_name` are high cardinality; `pod_name` is orchestrator level; most `kube_*` tags are low. Raising the Agent's cardinality setting multiplies custom metric series, so it can change a customer's bill.

Sources: [Kubernetes tag extraction](https://docs.datadoghq.com/containers/kubernetes/tag/), [Container log collection troubleshooting](https://docs.datadoghq.com/containers/troubleshooting/log-collection/).

## Troubleshooting method

Work from the outside in: is the Agent running, can it reach Datadog, can it read the node, is the specific container selected, and only then is the data shaped wrong. Each step has one command that answers it.

| Layer | Question | Command or place to look |
| --- | --- | --- |
| 1. Deployment | Are Agent and Cluster Agent pods Running and Ready? | `kubectl get pods -n datadog -o wide`, `kubectl describe pod`, `kubectl logs <pod> -c agent` |
| 2. Intake | Valid API key, right site, forwarder healthy? | `kubectl exec <agent-pod> -c agent -- agent status` (Forwarder, API Key sections) |
| 3. Node access | Can it reach kubelet and the runtime? | `agent status` (Collector, kubelet check errors), Agent log lines mentioning kubelet or x509 |
| 4. Selection | Did Autodiscovery pick up this container and config? | `agent configcheck`, `agent status` (Running Checks, Logs Agent integrations) |
| 5. Collection | Is the check or log tailer healthy and producing data? | `agent check <name>`, `agent stream-logs --name <ns/pod/container>` |
| 6. Shape | Are tags, service names and versions right? | Agent tagger list: `agent tagger-list`, plus the tags shown on the data in Datadog |
| 7. Cluster level | Events, leader election, cluster checks, metadata | `kubectl exec <cluster-agent-pod> -- agent status`, `agent clusterchecks`, `agent metamap` |

### Rules of thumb

- The Node Agent on the same node as the workload is the one that matters; find it with `kubectl get pod <app-pod> -o wide`, then pick the Agent pod on that node.
- Read `agent status` top to bottom before anything else; most answers are an error line in it.
- Compare a working and a non-working container side by side with `configcheck`.
- Change one thing, then re-check the same command.

### In the Datadog UI

The Containers page and Kubernetes Explorer show what the Agent reports per pod and container, including restarts and terminated reasons. Orchestrator Explorer shows resource manifests as the Cluster Agent sees them. If a pod is visible in `kubectl` but missing there, start at layers 2 and 3. The UI also keeps the last known state of a pod that no longer exists, so a stale grey row with `ERROR` and `0/1` can be a terminated pod, not a live problem; confirm with `kubectl get pods`.

### What to collect for a ticket

Node Agent flare and Cluster Agent flare (`agent flare <CASE_ID>` run in each pod), `kubectl describe pod` output, the deployment manifest or Helm values, and a cURL result from inside the Agent container for any metrics endpoint it cannot scrape.

Source: [Container troubleshooting](https://docs.datadoghq.com/containers/troubleshooting/).

## Symptom to cause

Most tickets match one of these patterns; confirm with the listed command before proposing a fix.

| Symptom | Likely cause | How to confirm | Fix |
| --- | --- | --- | --- |
| No host, no containers at all | Invalid API key, wrong `DD_SITE`, egress or proxy blocked | `agent status` forwarder and API key section; Agent log shows 403 or connection errors | Correct secret and site, set proxy |
| Host appears, `kubernetes.*` and `container.*` missing | Kubelet unreachable: TLS verification, wrong host, RBAC | `agent status` kubelet check error; x509 or connection refused in Agent log | Fix kubelet host or set `DD_KUBELET_TLS_VERIFY=false` where certs are self-signed (kind, some on-prem) |
| Data missing for one node only | DaemonSet pod not scheduled there (taints, nodeSelector, resources) | `kubectl get ds,pods -n datadog -o wide` | Add tolerations, free resources |
| No logs anywhere | Log collection disabled or log paths not mounted | `agent status` shows "Logs Agent is not running" | Enable logs in Helm or Operator config |
| Logs missing for some containers | `containerCollectAll` off and no annotation; annotation on Deployment instead of pod template; container name mismatch; exclusion rules | `agent status` Logs Agent integrations list; `agent configcheck` | Move annotation to pod template, match container name |
| `LogsProcessed: 0`, `LogsSent: 0` | Logs enabled but no container selected | `agent status` | Select containers via `containerCollectAll` or annotations |
| Logs partial or lost during rotation | Backpressure or rotation before read | `datadog.agent.logs.bytes_missed` metric, Agent log rotation warning | Tune logs pipeline, reduce volume |
| Integration metrics missing (redis, nginx, ...) | Wrong container name or port in annotation, auth failure, annotation on wrong object | `agent configcheck`, `agent status` Running Checks, `agent check <name>` | Fix config; verify endpoint with cURL from the Agent container |
| `env`, `service`, `version` tags missing | Unified Service Tagging labels not on pod template, env vars unset | `agent tagger-list`, pod YAML, tags on the data | Put labels on pod template and set `DD_ENV`, `DD_SERVICE`, `DD_VERSION` |
| Cluster-level data missing (events, KSM, cluster checks) | Cluster Agent down, leader election, RBAC | Cluster Agent `agent status`, `agent clusterchecks` | Fix RBAC, check leader lease |
| Traces missing | Trace endpoint not reachable from the app, app not instrumented, injection missed because pod started before Cluster Agent | App tracer startup log, Agent APM status | Fix `DD_AGENT_HOST` or socket, restart pods after Cluster Agent is ready |
| HPA on Datadog metric not scaling | Invalid query in DatadogMetric; one bad query invalidates all | `kubectl describe hpa`, `kubectl describe datadogmetric` | Correct the query |
| etcd, apiserver, scheduler checks absent on EKS/GKE/AKS | Control plane not accessible on managed services | Expected behavior | Document as limitation |
| Container restarts, `OOMKilled` | Memory limit lower than workload need | `kubectl describe pod` last state; Kubernetes Explorer; restarts graph | Raise limit or fix leak |
| Agent pod itself restarts | Agent memory or CPU limit too low for the workload | `kubectl describe pod` of the Agent, Agent log | Raise Agent resources |

Sources: [Container troubleshooting](https://docs.datadoghq.com/containers/troubleshooting/), [Cluster Agent troubleshooting](https://docs.datadoghq.com/containers/troubleshooting/cluster-agent/), [Missing log bytes](https://docs.datadoghq.com/agent/troubleshooting/missing_log_bytes/).

## Command toolbox for the labs

Each command answers one question. Run Agent commands in the Node Agent on the same node as the workload; `kubectl -n datadog get pods -o wide` and `kubectl -n labs get pods -o wide` show which one that is.

| Question | Command | Notes |
| --- | --- | --- |
| Where does each pod run? | `kubectl -n labs get pods -o wide` | The `NODE` column. Namespaces span nodes and nodes run several namespaces |
| What are the container names? | `kubectl -n labs get pods -o 'custom-columns=POD:.metadata.name,CONTAINERS:.spec.containers[*].name'` | Quote the argument in zsh, or `[*]` is treated as a file pattern. The Autodiscovery key must equal this name |
| What is wrong with this pod or node? | `kubectl describe pod <pod> -n <ns>` and `kubectl describe node <node>` | Events, exit codes, taints, and the pods on a node |
| Why does a pod keep restarting? | `kubectl logs <pod> -n <ns> -c <container> --previous` | `--previous` reads the instance that died. Read WARN and ERROR from the top; the last line is often a consequence |
| Is the Agent healthy and reaching Datadog? | `kubectl -n datadog exec <agent-pod> -c agent -- agent status` | Options for kubectl go before `--`; the Agent command goes after |
| What did Autodiscovery schedule? | `agent configcheck` and the Logs Agent section of `agent status` | A container missing here was not selected |
| What changed in the Helm release? | `helm history datadog -n datadog`, then `helm get values datadog -n datadog --revision <n>` and `diff` | The ticket question "what did you change?" |
| How do I change a Helm value? | Edit the values file and run `helm upgrade <release> datadog/datadog -n <ns> -f values.yaml` | Flags may go before or after the release and chart; release comes before chart |
| Where is an annotation set? | `kubectl -n labs get deploy <name> -o yaml \| grep -B3 -A6 "ad.datadoghq.com"` | Only `spec.template.metadata.annotations` reaches the pods |
| Did my rollout finish, can I undo it? | `kubectl -n labs rollout status deploy/<name>` and `kubectl -n labs rollout undo deploy/<name>` | A stalled rollout leaves a mix of old and new pods |

### Changing a Deployment

A Deployment creates a ReplicaSet and the ReplicaSet creates the pods, so a change only reaches the pods if it is in `spec.template`. Changing the template creates new pods; changing the Deployment's own metadata does not.

Recommended practice: change the manifest file and apply it. The file stays the source of truth, usually in Git, and a later apply does not undo your fix. Work on a copy, review the change, then apply:

```bash
cp apps.yaml ~/my-apps.yaml
nano ~/my-apps.yaml
kubectl diff -f ~/my-apps.yaml
kubectl apply -f ~/my-apps.yaml
kubectl -n labs rollout status deploy/<name>
```

`kubectl diff` prints what would change in the cluster before you apply it. Use `kubectl edit` for quick investigation and `kubectl patch` for one-field changes in scripts; neither leaves a file behind, so the file and the cluster drift apart, and a later `apply` can leave stale keys that the file never mentions.

| Task | Command | Notes |
| --- | --- | --- |
| Read the template | `kubectl -n labs get deploy <name> -o yaml` | Look under `spec.template` for annotations, labels and container names |
| Container names in the template | `kubectl -n labs get deploy <name> -o jsonpath='{.spec.template.spec.containers[*].name}'` | The name a Datadog annotation must match |
| Edit interactively | `kubectl -n labs edit deploy <name>` | Saving applies the change. Use `KUBE_EDITOR=nano` to avoid `vi` modes |
| Change one field without an editor | `kubectl -n labs patch deploy <name> --type merge -p '<json>'` | Setting a key to `null` removes it. Quote the JSON with single quotes |
| Annotation on the pod template | `kubectl -n labs patch deploy <name> --type merge -p '{"spec":{"template":{"metadata":{"annotations":{"ad.datadoghq.com/<container>.logs":"[{\"source\":\"x\",\"service\":\"y\"}]"}}}}}'` | Replace `<container>` with the real container name |
| Wait for the rollout | `kubectl -n labs rollout status deploy/<name>` | Returns when the new pods are ready or times out |
| See earlier revisions | `kubectl -n labs rollout history deploy/<name>` | One revision per template change |
| Go back | `kubectl -n labs rollout undo deploy/<name>` | Restores the previous template |
| Restart without changing anything | `kubectl -n labs rollout restart deploy/<name>` | Recreates the pods, for example after changing a Secret |
| Confirm the change reached the pod | `kubectl -n labs get pod <new-pod> -o yaml` and look for the annotation | Pod names change after each rollout, and the new pod can land on another node |

For the Datadog Agent itself, which is a DaemonSet managed by Helm, change the Helm values instead of editing the DaemonSet, or the next `helm upgrade` undoes the edit.

### Shell best practices

- A wrong namespace gives `NotFound`: add `-n <namespace>` or set one with `kubectl config set-context --current --namespace=<ns>`.
- Quotes come in pairs. A prompt that shows `dquote>` is waiting for a closing quote: press Ctrl+C and retype.
- `grep -i` ignores case, `-A<n>` and `-B<n>` show lines after and before, `-v` excludes lines. Raise the number when the output cuts off what you need.
- `less` shows long output: `/text` searches, `n` goes to the next match, `q` quits.
- `kubectl edit` opens `vi`. Press `o` to start typing, `Esc` then `:wq` to save, `:q!` to leave without saving. `KUBE_EDITOR=nano kubectl edit ...` uses nano instead.
- `zsh` treats unquoted `[`, `*` and `?` as file patterns: quote arguments that contain them.

Sources: [Container Troubleshooting](https://docs.datadoghq.com/containers/troubleshooting/), [Kubernetes log collection](https://docs.datadoghq.com/containers/kubernetes/log/#autodiscovery-annotations), [Container Log Collection Troubleshooting](https://docs.datadoghq.com/containers/troubleshooting/log-collection/?tab=kubernetes#autodiscovery-configuration).

## Lab scenarios

Each lab deploys a deliberately broken setup on a local kind cluster. Participants get the customer's symptom only, then diagnose with the commands from the method section. Facilitator solutions are in the repo.

| Lab | Customer says | Root cause (hidden) | Layer | Skills practiced |
| --- | --- | --- | --- | --- |
| 1. Silent Agent | "Agent pods are Running but nothing shows in Datadog" | Invalid API key in the secret | 2 Intake | `agent status`, forwarder section, pod logs |
| 2. Agent pod restarting after a Helm change | "The Helm upgrade never finished and one Agent pod keeps restarting" | Kubelet TLS verification fails (kind's self-signed certs); the Agent cannot determine its hostname and exits. The log's last line says hostname, the first kubelet warning is the cause. | 3 Node access | `agent status` kubelet errors, `kubectl logs --previous`, pod ages, Helm values |
| 3. Missing logs | "Logs from my API do not appear, other services are fine" | Logs annotation on the Deployment, and container name mismatch | 4 Selection | `configcheck`, Logs Agent integrations, `stream-logs` |
| 4. Redis metrics gone | "Redis integration shows no data" | Wrong port in the Autodiscovery check config | 5 Collection | `configcheck`, Running Checks, `agent check redisdb`, cURL or `redis-cli` from the Agent |
| 5. Tags do not line up | "Service and env are empty so my dashboards and monitors show nothing" | Unified Service Tagging labels on the Deployment, not the pod template | 6 Shape | `tagger-list`, pod YAML, tags in the Containers page |
| 6. Bonus: restarts | "My pod keeps restarting" | Memory limit below workload need (`OOMKilled`) | Datadog UI | Kubernetes Explorer, Containers page, restarts and terminated reason |

### Facilitation tips

- Run labs 1 and 2 as a guided demo if time is short; they are the most common real-world first failures.
- Ask participants to state a hypothesis and the command that would confirm it before they run anything.
- Debrief each lab with the same three questions: which layer failed, which command proved it, what would you tell the customer.

## FAQ and doubts cheat sheet

| Question | Short answer |
| --- | --- |
| Node Agent or Cluster Agent: what is the difference? | The Node Agent (DaemonSet) collects from its own node: kubelet, runtime, logs, checks. The Cluster Agent (Deployment) talks to the API server once for cluster-level data, enriches Node Agents with metadata, dispatches cluster checks and runs the admission controller. |
| Is the Cluster Agent required? | It is enabled by default with Operator v1.0.0+ and Helm chart v2.7.0+, and Datadog strongly recommends it. Without it you lose cluster events, cluster checks, HPA on Datadog metrics and admission-controller injection. |
| Which Agent pod do I exec into? | The one on the same node as the affected pod: `kubectl get pod <pod> -o wide`, then pick the DaemonSet pod on that node. |
| Helm or Operator: how do I tell what the customer used? | `helm list -A` and `kubectl get datadogagent -A`. Both are supported; fixes differ only in where the setting lives (values file versus `DatadogAgent` spec). |
| Why do my Deployment annotations or labels do nothing? | The Agent reads pods. Only `spec.template.metadata` reaches the pod. Deployment metadata does not propagate. |
| Do I need an annotation for logs? | Not if `containerCollectAll` is enabled. Otherwise each container needs a logs configuration via annotation (or file config). |
| Where does the Agent read container logs from? | `/var/log/pods` on the node for Kubernetes (with the Agent pod mounting it); for Docker, `/var/lib/docker/containers`, with the Docker socket as fallback. |
| Why does the container name in the annotation matter? | `ad.datadoghq.com/<container>.logs` matches the container name in the pod spec. A different name is silently ignored. |
| Which tags are low versus high cardinality? | Most `kube_*` tags and `image_*` tags are low; `pod_name` is orchestrator level; `container_id` and `display_container_name` are high. Higher cardinality can raise custom metric counts. |
| Why are etcd and apiserver metrics missing on EKS, GKE, AKS? | The managed control plane is not accessible, so those checks cannot run. |
| Kubelet check fails with x509 errors. What now? | The kubelet certificate is not trusted. Either fix the CA or SAN, or set `DD_KUBELET_TLS_VERIFY=false` (Helm: `datadog.kubelet.tlsVerify: false`) when certificates are self-signed. |
| Env vars or tags are not injected by the admission controller. | The Cluster Agent must be running before the application pods are created; restart the pods afterwards. |
| How does this work on Fargate? | No node access and no DaemonSet. The Agent runs as a sidecar (ECS Fargate task, or EKS Fargate via the admission controller), and logs use a log router or forwarding. See the dedicated Fargate docs. |
| What do I ask for in a ticket? | Node Agent and Cluster Agent flares, `kubectl describe pod` of the Agent and the app, the manifest or Helm values, and cURL output from the Agent to any endpoint it cannot scrape. |
| How do I get Agent logs? | `kubectl logs <agent-pod> -c agent` (add `-c trace-agent` or `-c process-agent` for those). Raise the level with `DD_LOG_LEVEL=debug` temporarily. |

Sources: [Container troubleshooting](https://docs.datadoghq.com/containers/troubleshooting/), [Cluster Agent](https://docs.datadoghq.com/containers/cluster_agent/).
