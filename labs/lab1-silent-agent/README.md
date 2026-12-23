# Lab 1 – Silent Agent  (~10 min)

**Customer says:** "We installed Datadog on our cluster. The Agent pods are all Running, but I see nothing in Datadog."

## Setup
```bash
./labs/lab1-silent-agent/break.sh
```
Wait ~1 minute, then confirm in Datadog that your cluster (`kube_cluster_name:tse-lab-<you>`) stops reporting new data.

## Your job
1. State a hypothesis about which layer is failing (see the 7-layer table in the study guide).
2. Name the command that would prove it, then run it.
3. Find the root cause and fix it. Verify data flows again.

## Rules
- No peeking at `break.sh`. Hints are in `SOLUTION.md` (read one hint at a time).
- Use `source scripts/lib.sh` helpers if you want the Agent pod on the right node.
