#!/usr/bin/env bash
# Prints the CPU of acme-web-01 and the alarm state every 15 seconds until the alarm fires.
set -uo pipefail
REGION="${AWS_REGION:-us-east-1}"
IID=$(grep '^INSTANCE_ID=' /tmp/n8n-ops-demo.state | cut -d= -f2)
while true; do
  CPU=$(aws cloudwatch get-metric-statistics --region "$REGION" --namespace AWS/EC2 --metric-name CPUUtilization \
    --dimensions Name=InstanceId,Value="$IID" --start-time "$(date -u -d '-4 min' +%FT%TZ)" --end-time "$(date -u +%FT%TZ)" \
    --period 60 --statistics Average --query 'sort_by(Datapoints,&Timestamp)[-1].Average' --output text 2>/dev/null)
  STATE=$(aws cloudwatch describe-alarms --region "$REGION" --alarm-names acme-web-01-cpu-high --query 'MetricAlarms[0].StateValue' --output text)
  printf '%s UTC  cpu %s%%  alarm %s\n' "$(date -u +%H:%M:%S)" "$(printf '%.0f' "${CPU/None/0}" 2>/dev/null || echo 0)" "$STATE"
  [ "$STATE" = "ALARM" ] && { echo "==> Alarm fired. CloudWatch sent it to SNS, and SNS put it in the SQS queue."; break; }
  sleep 15
done
