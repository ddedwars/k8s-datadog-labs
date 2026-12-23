# Lab 1 – Facilitator solution

**Root cause:** the `datadog-secret` holds an invalid API key. The Agent starts fine (Running/Ready) but every payload is rejected at intake.

**Layer:** 2 – Intake.

## Hint ladder
1. Pod status is not proof of data flow. Which section of `agent status` talks about sending data?
2. Look at the Forwarder / API Keys part of `agent status`.
3. Check the Agent container logs for HTTP 403 / "API key" errors.

## Commands
```bash
source scripts/lib.sh
kubectl -n datadog get pods
kubectl -n datadog exec ds/datadog -c agent -- agent status | sed -n '/Forwarder/,/Endpoints/p'
kubectl -n datadog logs ds/datadog -c agent --tail=50 | grep -i -E "api key|403|forbidden"
```
Expected: the API key status reports the key as invalid / rejected (wording varies by Agent version), and the forwarder logs 403-style errors.

## Fix
`DD_API_KEY=<sandbox key> ./labs/lab1-silent-agent/fix.sh`

## Teaching points
- Running ≠ reporting. Always read `agent status` before touching manifests.
- Wrong **site** (`DD_SITE`) produces a similar picture: valid key, wrong region. Ask the customer which URL they log into.
- A proxy/egress block shows connection errors rather than 403.
- Ticket ingredients: Node Agent flare, Helm values/manifest (redact the key), `describe pod`.
