#!/usr/bin/env bash
set -euo pipefail
umask 077

CONF="$HOME/.kube/final-project-deployer.conf"
NS="final-project"

TOKEN="$(kubectl --context kind-acs730 \
  -n "$NS" create token final-project-deployer \
  --duration=1h)"

mkdir -p "$HOME/.kube"

kubectl --context kind-acs730 \
  config view --minify --raw > "$CONF"

chmod 600 "$CONF"

KUBECONFIG="$CONF" kubectl config unset users >/dev/null

KUBECONFIG="$CONF" kubectl config set-credentials \
  final-project-deployer --token="$TOKEN" >/dev/null

KUBECONFIG="$CONF" kubectl config set-context --current \
  --user=final-project-deployer \
  --namespace="$NS" >/dev/null

unset TOKEN

echo "Final Project deployer kubeconfig created."

KUBECONFIG="$CONF" kubectl auth can-i \
  patch deployments -n "$NS"
