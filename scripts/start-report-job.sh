#!/usr/bin/env bash
# Starts the CPU-hungry "nightly report job" on acme-web-01 through SSM Run Command (no SSH).
# This is the real incident: CPU goes to 100%, the alarm fires about 1 to 3 minutes later.
set -euo pipefail
REGION="${AWS_REGION:-us-east-1}"
IID=$(grep '^INSTANCE_ID=' /tmp/n8n-ops-demo.state | cut -d= -f2)
CMD=$(aws ssm send-command --region "$REGION" --instance-ids "$IID" --document-name AWS-RunShellScript \
  --comment "start nightly report job" \
  --parameters 'commands=["nohup /opt/acme/report-job.sh >/dev/null 2>&1 &"]' \
  --query Command.CommandId --output text)
echo "==> Report job started on $IID (SSM command ${CMD:0:8})"
echo "==> Watch: CPU climbs now, the alarm needs one full minute above 80%"
