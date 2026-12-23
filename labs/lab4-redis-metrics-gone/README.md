# Lab 4 – Redis metrics gone  (~10 min)

**Customer says:** "We enabled the Redis integration with an annotation, but no `redis.*` metrics appear."

## Setup
```bash
./labs/lab4-redis-metrics-gone/break.sh
```

## Your job
1. Is the check *scheduled* (selection) or *failing* (collection)? Which commands tell these apart?
2. Find the error message the check reports.
3. Prove the cause from inside the Agent container (not only by reading YAML), then fix it.
