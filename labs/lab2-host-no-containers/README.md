# Lab 2 – Agent pod keeps restarting after a Helm change  (~10 min)

**Customer says:** "We changed our Datadog Helm values. The upgrade never finished, one Agent pod keeps restarting, and the data for that node is gone."

## Setup
```bash
./labs/lab2-host-no-containers/break.sh
```
(This is a Helm upgrade. It will not wait for a healthy rollout. Think about what you would ask the customer to see their Helm values.)

## Your job
1. Which pod is unhealthy, and on which node? Why is the other node still fine?
2. Which layer is failing? Find the first message in the Agent log that explains why it exits, not only the last one.
3. Fix it **through Helm values**, not by editing pods by hand.
