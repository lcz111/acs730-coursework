#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

export AWS_DEFAULT_REGION=us-east-1

NS="final-project"
CLUSTER="acs730"
TF_DIR="final-project/terraform/dev"

TAG="sha-$(git rev-parse --short=12 HEAD)"
IMAGE="acs730-final-frontend:$TAG"

echo "===== AWS Credential Identity ====="
aws sts get-caller-identity
aws configure list

echo "===== Terraform Security Gate ====="
tfsec "$TF_DIR" --minimum-severity HIGH --no-color

echo "===== Terraform Infrastructure ====="
terraform -chdir="$TF_DIR" init -input=false
terraform -chdir="$TF_DIR" validate
terraform -chdir="$TF_DIR" plan \
  -input=false -no-color -out=tfplan

terraform -chdir="$TF_DIR" apply \
  -input=false -no-color tfplan

BACKEND_IP="$(terraform -chdir="$TF_DIR" \
  output -json backend_public_ips | jq -er '.[0]')"

BACKEND_URL="http://$BACKEND_IP"

echo "Backend URL: $BACKEND_URL"

echo "===== Ansible Configuration ====="
(
  cd final-project/ansible
  ansible-playbook site.yml
)

echo "===== Backend Health Check ====="
curl -fsS --retry 5 --retry-all-errors \
  --retry-delay 3 --max-time 10 \
  "$BACKEND_URL/healthz"

echo
echo "===== Docker Build ====="
docker build -t "$IMAGE" final-project/app/

echo "===== Load Image into kind ====="
kind load docker-image "$IMAGE" --name "$CLUSTER"

echo "===== Kubernetes Credentials ====="
bash final-project/scripts/mint-deployer-kubeconfig.sh

export KUBECONFIG="$HOME/.kube/final-project-deployer.conf"

echo "===== Kubernetes ConfigMap ====="
kubectl -n "$NS" create configmap frontend-config \
  --from-literal="BACKEND_URL=$BACKEND_URL" \
  --dry-run=client -o yaml | kubectl apply -f -

echo "===== Kubernetes Service ====="
kubectl apply -f final-project/k8s/service.yaml

echo "===== Kubernetes Deployment ====="
kubectl set image \
  -f final-project/k8s/deployment.yaml \
  app="$IMAGE" \
  --local -o yaml | kubectl apply -f -

echo "===== Wait for Rolling Update ====="
kubectl -n "$NS" rollout status \
  deployment/frontend --timeout=180s

echo "===== Frontend Health Check ====="
curl -fsS --retry 5 --retry-all-errors \
  --retry-delay 2 --max-time 10 \
  http://localhost:30080/healthz | jq

echo "===== Two-Service Integration Test ====="
curl -fsS --retry 5 --retry-all-errors \
  --retry-delay 2 --max-time 10 \
  http://localhost:30080/ | jq -e '
    select(
      .status == "ok" and
      .service == "acs730-frontend" and
      .backend.status == "ok" and
      .backend.service == "acs730-backend"
    )
  '

echo "===== Kubernetes Resources ====="
kubectl -n "$NS" get deployments,replicasets,pods,services -o wide

echo "===== Deployment Completed ====="
echo "Commit: $(git rev-parse HEAD)"
echo "Image: $IMAGE"
