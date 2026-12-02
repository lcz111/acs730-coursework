#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

export AWS_DEFAULT_REGION=us-east-1
export AWS_PAGER=""

GOLDEN_AMI="${GOLDEN_AMI:?Set GOLDEN_AMI to an available Golden AMI ID}"
BASE_AMI="${BASE_AMI:?Set BASE_AMI to the base AMI ID}"
SUBNET="${SUBNET:?Set SUBNET to the target subnet ID}"
SG="${SG:?Set SG to the active Terraform security group ID}"

get_instance_field() {
    aws ec2 describe-instances \
        --instance-ids "$1" \
        --query "Reservations[0].Instances[0].$2" \
        --output text
}

wait_ssm() {
    local id="$1"

    for attempt in $(seq 1 60); do
        status=$(aws ssm describe-instance-information \
            --filters "Key=InstanceIds,Values=$id" \
            --query 'InstanceInformationList[0].PingStatus' \
            --output text)

        if [[ "$status" == "Online" ]]; then
            echo "SSM Online: $id"
            return 0
        fi

        sleep 5
    done

    echo "ERROR: SSM timeout"
    return 1
}

measure_http() {
    local id="$1"
    local label="$2"
    local ip launch start ready elapsed code body

    ip=$(get_instance_field "$id" PublicIpAddress)
    launch=$(get_instance_field "$id" LaunchTime)
    start=$(date -d "$launch" +%s)
    body=$(mktemp)

    for attempt in $(seq 1 180); do
        code=$(curl -s --connect-timeout 2 --max-time 3 \
            -o "$body" -w '%{http_code}' \
            "http://$ip/" || true)

        if [[ "$code" == "200" ]] &&
           grep -q "ACS730 Assignment 2" "$body"; then

            ready=$(date +%s)
            elapsed=$((ready - start))

            echo "$label Instance ID: $id" >&2
            echo "$label Public IP: $ip" >&2
            echo "$label Launch Time: $launch" >&2
            echo "$label HTTP Ready: $(date -u -d "@$ready" +%FT%TZ)" >&2
            echo "$label HTTP Status: 200" >&2
            echo "$label Elapsed: $elapsed seconds" >&2

            rm -f "$body"
            echo "$elapsed"
            return 0
        fi

        sleep 2
    done

    rm -f "$body"
    echo "ERROR: HTTP timeout" >&2
    return 1
}

echo "========================================"
echo "ACS730 Assignment 2 - Boot Comparison"
echo "Test Date: $(date -u +%FT%TZ)"
echo "========================================"

echo
echo "=== Method A: Terraform + Ansible ==="

cd "$ROOT/terraform"

terraform apply -auto-approve \
    -replace=aws_instance.web -no-color

TF_ID=$(terraform output -raw instance_id)

echo "Terraform Instance: $TF_ID"

ACTUAL_AMI=$(get_instance_field "$TF_ID" ImageId)

if [[ "$ACTUAL_AMI" != "$BASE_AMI" ]]; then
    echo "ERROR: Base AMI differs from Packer source AMI"
    exit 1
fi

wait_ssm "$TF_ID"

cd "$ROOT/ansible"

ansible-playbook site.yml

TF_SECONDS=$(measure_http "$TF_ID" "Terraform+Ansible")

echo
echo "=== Method B: Golden AMI ==="

GOLDEN_ID=$(aws ec2 run-instances \
    --image-id "$GOLDEN_AMI" \
    --instance-type t3.micro \
    --subnet-id "$SUBNET" \
    --security-group-ids "$SG" \
    --associate-public-ip-address \
    --iam-instance-profile Name=LabInstanceProfile \
    --metadata-options HttpTokens=required \
    --count 1 \
    --tag-specifications \
    'ResourceType=instance,Tags=[{Key=Name,Value=acs730-a2-golden-test},{Key=Course,Value=ACS730},{Key=Assignment,Value=assignment2},{Key=Role,Value=golden-test}]' \
    --query 'Instances[0].InstanceId' \
    --output text)

echo "Golden Instance: $GOLDEN_ID"

GOLDEN_SECONDS=$(measure_http "$GOLDEN_ID" "Golden AMI")

echo
echo "========================================"
echo "FINAL RESULTS"
echo "========================================"
echo "Terraform + Ansible: $TF_SECONDS seconds"
echo "Golden AMI:          $GOLDEN_SECONDS seconds"
echo "Time saved:          $((TF_SECONDS - GOLDEN_SECONDS)) seconds"

awk -v a="$TF_SECONDS" -v b="$GOLDEN_SECONDS" \
    'BEGIN {
        if (a > 0)
            printf "Time reduction: %.2f%%\n", (a-b)/a*100
    }'

echo "Terraform Instance ID: $TF_ID"
echo "Golden Instance ID: $GOLDEN_ID"
echo "========================================"
