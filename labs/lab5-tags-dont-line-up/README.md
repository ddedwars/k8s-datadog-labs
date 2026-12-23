# Lab 5 – Tags don't line up  (~10 min)

**Customer says:** "Our dashboards and monitors are scoped on `service:checkout` and `env:staging`, but there is no data. The pods are clearly running and I can see the container metrics under `kube_deployment:checkout`."

## Setup
```bash
./labs/lab5-tags-dont-line-up/break.sh
```

## Your job
1. In Datadog, find the `checkout` containers (Containers page or Metrics Explorer, filter `kube_deployment:checkout`). Which of `env`, `service`, `version` are present?
2. Use the Agent to list the tags it assigns to this pod's containers.
3. Find why Unified Service Tagging is not applied, fix it, and verify the tags.
