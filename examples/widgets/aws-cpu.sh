#!/bin/sh
# CPU of one EC2 instance over the last three hours. Needs the AWS CLI, signed in (`aws configure`).
INSTANCE=i-YOUR_ID
points=$(aws cloudwatch get-metric-statistics --namespace AWS/EC2 --metric-name CPUUtilization \
  --dimensions Name=InstanceId,Value="$INSTANCE" --statistics Average --period 300 \
  --start-time "$(date -u -v-3H +%FT%TZ)" --end-time "$(date -u +%FT%TZ)" \
  --query 'sort_by(Datapoints,&Timestamp)[].Average' --output json) || exit 1
echo "{\"title\": \"EC2 CPU %\", \"detail\": \"$INSTANCE\", \"points\": $points}"
