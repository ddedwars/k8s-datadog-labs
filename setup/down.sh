#!/usr/bin/env bash
set -euo pipefail
CLUSTER="tse-lab-$(whoami | tr -cd 'a-z0-9-' )"
kind delete cluster --name "$CLUSTER"
