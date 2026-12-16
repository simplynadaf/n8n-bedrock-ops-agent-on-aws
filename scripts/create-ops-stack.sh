#!/usr/bin/env bash
# Creates everything the AWS Ops agent demo needs, in one region:
#   EC2 acme-web-01 (t3.micro, tag demo=ops-agent, no inbound ports, logs to CloudWatch)
#   CloudWatch alarm (CPU > 80% for 1 minute) -> SNS -> SQS (+ dead-letter queue)
#   IAM user n8n-ops-agent (read-only + Nova Pro) and role n8n-ops-reboot (reboot tagged instances only)
# Secrets go to /tmp/n8n-ops-demo.env (chmod 600). Run teardown-ops-stack.sh to delete it all.
set -euo pipefail
cd "$(dirname "$0")/.."
REGION="${AWS_REGION:-us-east-1}"
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
STATE=/tmp/n8n-ops-demo.state
umask 077
: > "$STATE"
save() { echo "$1=$2" >> "$STATE"; }
fill() { sed -e "s/__ACCOUNT__/$ACCOUNT/g" -e "s/__REGION__/$REGION/g" "$1"; }

echo "==> Log group /acme/web-01 (kept 1 day)"
aws logs create-log-group --region "$REGION" --log-group-name /acme/web-01
aws logs put-retention-policy --region "$REGION" --log-group-name /acme/web-01 --retention-in-days 1
aws logs create-log-stream --region "$REGION" --log-group-name /acme/web-01 --log-stream-name app

echo "==> Instance role: write app logs + SSM (no SSH anywhere)"
aws iam create-role --role-name n8n-ops-demo-instance --tags Key=demo,Value=ops-agent \
  --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}' >/dev/null
aws iam attach-role-policy --role-name n8n-ops-demo-instance --policy-arn arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore
aws iam put-role-policy --role-name n8n-ops-demo-instance --policy-name write-app-logs --policy-document \
  "{\"Version\":\"2012-10-17\",\"Statement\":[{\"Effect\":\"Allow\",\"Action\":[\"logs:PutLogEvents\",\"logs:CreateLogStream\"],\"Resource\":\"arn:aws:logs:$REGION:$ACCOUNT:log-group:/acme/web-01:*\"}]}"
aws iam create-instance-profile --instance-profile-name n8n-ops-demo-instance >/dev/null
aws iam add-role-to-instance-profile --instance-profile-name n8n-ops-demo-instance --role-name n8n-ops-demo-instance
sleep 10   # IAM is eventually consistent

echo "==> Security group with no inbound rules"
VPC=$(aws ec2 describe-vpcs --region "$REGION" --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text)
SG=$(aws ec2 create-security-group --region "$REGION" --group-name n8n-ops-demo --description "ops agent demo, no inbound" --vpc-id "$VPC" --query GroupId --output text)
save SG "$SG"

echo "==> EC2 acme-web-01 (t3.micro, 1 minute metrics)"
AMI=$(aws ssm get-parameter --region "$REGION" --name /aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64 --query Parameter.Value --output text)
for i in 1 2 3 4 5; do
  IID=$(aws ec2 run-instances --region "$REGION" --image-id "$AMI" --instance-type t3.micro \
    --iam-instance-profile Name=n8n-ops-demo-instance --security-group-ids "$SG" --monitoring Enabled=true \
    --metadata-options HttpTokens=required --user-data file://scripts/user-data.sh \
    --credit-specification CpuCredits=unlimited \
    --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=acme-web-01},{Key=demo,Value=ops-agent}]' \
    --query 'Instances[0].InstanceId' --output text 2>/dev/null) && break
  sleep 8   # the instance profile can take a few seconds to show up
done
save INSTANCE_ID "$IID"
echo "    $IID"

echo "==> SQS queue + dead-letter queue, SNS topic"
DLQ_URL=$(aws sqs create-queue --region "$REGION" --queue-name n8n-ops-alarms-dlq --query QueueUrl --output text)
DLQ_ARN="arn:aws:sqs:$REGION:$ACCOUNT:n8n-ops-alarms-dlq"
Q_URL=$(aws sqs create-queue --region "$REGION" --queue-name n8n-ops-alarms --query QueueUrl --output text)
Q_ARN="arn:aws:sqs:$REGION:$ACCOUNT:n8n-ops-alarms"
TOPIC=$(aws sns create-topic --region "$REGION" --name n8n-ops-alarms --query TopicArn --output text)
POLICY=$(printf '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"sns.amazonaws.com"},"Action":"sqs:SendMessage","Resource":"%s","Condition":{"ArnEquals":{"aws:SourceArn":"%s"}}}]}' "$Q_ARN" "$TOPIC")
REDRIVE=$(printf '{"deadLetterTargetArn":"%s","maxReceiveCount":"3"}' "$DLQ_ARN")
jq -n --arg p "$POLICY" --arg r "$REDRIVE" '{Policy:$p, RedrivePolicy:$r, VisibilityTimeout:"300"}' > /tmp/n8n-ops-q.json
aws sqs set-queue-attributes --region "$REGION" --queue-url "$Q_URL" --attributes file:///tmp/n8n-ops-q.json
rm -f /tmp/n8n-ops-q.json
aws sns subscribe --region "$REGION" --topic-arn "$TOPIC" --protocol sqs --notification-endpoint "$Q_ARN" \
  --attributes RawMessageDelivery=true >/dev/null
save QUEUE_URL "$Q_URL"; save DLQ_URL "$DLQ_URL"; save TOPIC "$TOPIC"

echo "==> Alarm acme-web-01-cpu-high: CPU above 80% for 1 minute"
aws cloudwatch put-metric-alarm --region "$REGION" --alarm-name acme-web-01-cpu-high \
  --alarm-description "acme-web-01 CPU above 80 percent" \
  --namespace AWS/EC2 --metric-name CPUUtilization --dimensions Name=InstanceId,Value="$IID" \
  --statistic Average --period 60 --evaluation-periods 1 --datapoints-to-alarm 1 \
  --threshold 80 --comparison-operator GreaterThanThreshold --treat-missing-data notBreaching \
  --alarm-actions "$TOPIC"

echo "==> IAM user n8n-ops-agent (read-only) and role n8n-ops-reboot (tagged reboot only)"
EXTERNAL_ID="n8n-ops-$(openssl rand -hex 6)"
fill iam/agent-read-only.template.json > /tmp/n8n-ops-agent-policy.json
fill iam/reboot-role.template.json > /tmp/n8n-ops-reboot-policy.json
AGENT_POLICY=$(aws iam create-policy --policy-name n8n-ops-agent-read-only --policy-document file:///tmp/n8n-ops-agent-policy.json --query Policy.Arn --output text)
aws iam create-user --user-name n8n-ops-agent --tags Key=demo,Value=ops-agent >/dev/null
aws iam attach-user-policy --user-name n8n-ops-agent --policy-arn "$AGENT_POLICY"
TRUST=$(printf '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"AWS":"arn:aws:iam::%s:user/n8n-ops-agent"},"Action":"sts:AssumeRole","Condition":{"StringEquals":{"sts:ExternalId":"%s"}}}]}' "$ACCOUNT" "$EXTERNAL_ID")
# A brand new user can take a few seconds before IAM accepts it as a principal: retry quietly
for i in $(seq 1 15); do
  aws iam create-role --role-name n8n-ops-reboot --assume-role-policy-document "$TRUST" --max-session-duration 3600 \
    --tags Key=demo,Value=ops-agent >/dev/null 2>&1 && break
  [ "$i" = 15 ] && { echo "Could not create the reboot role (IAM still not ready). Run the script again." >&2; exit 1; }
  sleep 4
done
aws iam put-role-policy --role-name n8n-ops-reboot --policy-name reboot-tagged-only --policy-document file:///tmp/n8n-ops-reboot-policy.json
rm -f /tmp/n8n-ops-agent-policy.json /tmp/n8n-ops-reboot-policy.json
read -r KEY SECRET < <(aws iam create-access-key --user-name n8n-ops-agent --query 'AccessKey.[AccessKeyId,SecretAccessKey]' --output text)
save AGENT_POLICY "$AGENT_POLICY"

cat > /tmp/n8n-ops-demo.env <<EOF
AWS_ACCESS_KEY_ID=$KEY
AWS_SECRET_ACCESS_KEY=$SECRET
ROLE_ARN=arn:aws:iam::$ACCOUNT:role/n8n-ops-reboot
EXTERNAL_ID=$EXTERNAL_ID
QUEUE_URL=$Q_URL
INSTANCE_ID=$IID
REGION=$REGION
EOF
echo "==> Access key ${KEY:0:4}...${KEY: -4} and role details saved to /tmp/n8n-ops-demo.env (only you can read it)"
echo "==> Done. Instance $IID is booting; its first log lines arrive in about 2 minutes."
