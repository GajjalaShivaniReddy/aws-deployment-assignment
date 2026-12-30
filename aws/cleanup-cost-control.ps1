# Cost-Control Script: Stop Running EC2 Instances & Scale ECS Services to 0
# Prevents unexpected AWS Free Tier / billing charges when not actively testing.
param(
  [string]$Region = "ap-south-1",
  [string]$ClusterName = "shivani-fullstack-cluster"
)

Write-Host "Checking running EC2 instances tagged with Shivani..."
$RunningEc2 = aws ec2 describe-instances --region $Region `
  --filters "Name=tag:Name,Values=Shivani-*" "Name=instance-state-name,Values=running" `
  --query "Reservations[].Instances[].InstanceId" --output text

if ($RunningEc2) {
  Write-Host "Stopping EC2 instances: $RunningEc2"
  aws ec2 stop-instances --region $Region --instance-ids $RunningEc2.Split(" ") | Out-Null
} else {
  Write-Host "No running Shivani EC2 instances found."
}

Write-Host "Scaling ECS Fargate services to 0 (if cluster exists)..."
foreach ($svc in @("flask-backend-service", "express-frontend-service")) {
  aws ecs update-service --region $Region --cluster $ClusterName --service $svc --desired-count 0 2>$null | Out-Null
}
Write-Host "Done! Resources are stopped to minimize AWS charges."
