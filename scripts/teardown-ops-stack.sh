#!/usr/bin/env bash
# Deletes everything create-ops-stack.sh made. Safe to run twice.
set -uo pipefail
REGION="${AWS_REGION:-us-east-1}"
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
STATE=/tmp/n8n-ops-demo.state
get() { grep "^$1=" "$STATE" 2>/dev/null | cut -d= -f2-; }
q() { "$@" >/dev/null 2>&1; }

echo "==> Terminating acme-web-01"
IIDS=$(aws ec2 describe-instances --region "$REGION" --filters Name=tag:demo,Values=ops-agent Name=instance-state-name,Values=pending,running,stopping,stopped --query 'Reservations[].Instances[].InstanceId' --output text)
if [ -n "$IIDS" ]; then
  q aws ec2 terminate-instances --region "$REGION" --instance-ids $IIDS
  aws ec2 wait instance-terminated --region "$REGION" --instance-ids $IIDS
fi

echo "==> Deleting alarm, SNS topic, queues and log group"
q aws cloudwatch delete-alarms --region "$REGION" --alarm-names acme-web-01-cpu-high
q aws sns delete-topic --region "$REGION" --topic-arn "arn:aws:sns:$REGION:$ACCOUNT:n8n-ops-alarms"
for n in n8n-ops-alarms n8n-ops-alarms-dlq; do
  URL=$(aws sqs get-queue-url --region "$REGION" --queue-name "$n" --query QueueUrl --output text 2>/dev/null) && q aws sqs delete-queue --region "$REGION" --queue-url "$URL"
done
q aws logs delete-log-group --region "$REGION" --log-group-name /acme/web-01

echo "==> Deleting security group"
SG=$(aws ec2 describe-security-groups --region "$REGION" --filters Name=group-name,Values=n8n-ops-demo --query 'SecurityGroups[0].GroupId' --output text 2>/dev/null)
[ -n "$SG" ] && [ "$SG" != "None" ] && q aws ec2 delete-security-group --region "$REGION" --group-id "$SG"

echo "==> Deleting IAM user, policy and roles"
for k in $(aws iam list-access-keys --user-name n8n-ops-agent --query 'AccessKeyMetadata[].AccessKeyId' --output text 2>/dev/null); do
  q aws iam delete-access-key --user-name n8n-ops-agent --access-key-id "$k"; done
P="arn:aws:iam::$ACCOUNT:policy/n8n-ops-agent-read-only"
q aws iam detach-user-policy --user-name n8n-ops-agent --policy-arn "$P"
for v in $(aws iam list-policy-versions --policy-arn "$P" --query 'Versions[?!IsDefaultVersion].VersionId' --output text 2>/dev/null); do
  q aws iam delete-policy-version --policy-arn "$P" --version-id "$v"; done
q aws iam delete-policy --policy-arn "$P"
q aws iam delete-user --user-name n8n-ops-agent
q aws iam delete-role-policy --role-name n8n-ops-reboot --policy-name reboot-tagged-only
q aws iam delete-role --role-name n8n-ops-reboot
q aws iam remove-role-from-instance-profile --instance-profile-name n8n-ops-demo-instance --role-name n8n-ops-demo-instance
q aws iam delete-instance-profile --instance-profile-name n8n-ops-demo-instance
q aws iam detach-role-policy --role-name n8n-ops-demo-instance --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
q aws iam delete-role-policy --role-name n8n-ops-demo-instance --policy-name write-app-logs
q aws iam delete-role --role-name n8n-ops-demo-instance

rm -f "$STATE" /tmp/n8n-ops-demo.env
echo "==> Teardown complete. Nothing tagged demo=ops-agent or named n8n-ops-* is left."
