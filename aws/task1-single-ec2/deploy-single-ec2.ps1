# Task 1: Launch Single EC2 Instance (Free Tier t2.micro / t3.micro)
# Run with AWS CLI configured: aws configure
param(
  [string]$Region = "ap-south-1",
  [string]$KeyName = "shivani-aws-key",
  [string]$InstanceType = "t3.micro"
)

$ErrorActionPreference = "Stop"

Write-Host "1. Creating Security Group (ports 22, 80, 3000, 5000)..."
$VpcId = aws ec2 describe-vpcs --region $Region --filters "Name=isDefault,Values=true" --query "Vpcs[0].VpcId" --output text
$SgId = aws ec2 create-security-group `
  --region $Region `
  --group-name "aws-shivani-single-ec2-sg" `
  --description "SG for single EC2 hosting Flask and Express" `
  --vpc-id $VpcId `
  --query "GroupId" --output text

aws ec2 authorize-security-group-ingress --region $Region --group-id $SgId --protocol tcp --port 22   --cidr 0.0.0.0/0 | Out-Null
aws ec2 authorize-security-group-ingress --region $Region --group-id $SgId --protocol tcp --port 80   --cidr 0.0.0.0/0 | Out-Null
aws ec2 authorize-security-group-ingress --region $Region --group-id $SgId --protocol tcp --port 3000 --cidr 0.0.0.0/0 | Out-Null
aws ec2 authorize-security-group-ingress --region $Region --group-id $SgId --protocol tcp --port 5000 --cidr 0.0.0.0/0 | Out-Null

Write-Host "2. Looking up latest Ubuntu 24.04 LTS AMI..."
$AmiId = aws ec2 describe-images --region $Region `
  --owners 099720109477 `
  --filters "Name=name,Values=ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*" "Name=state,Values=available" `
  --query "sort_by(Images, &CreationDate)[-1].ImageId" --output text

Write-Host "3. Launching EC2 instance ($InstanceType)..."
$UserDataFile = Join-Path $PSScriptRoot "user-data.sh"
$InstanceId = aws ec2 run-instances `
  --region $Region `
  --image-id $AmiId `
  --instance-type $InstanceType `
  --key-name $KeyName `
  --security-group-ids $SgId `
  --user-data "file://$UserDataFile" `
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=Shivani-Single-EC2-FullStack}]" `
  --query "Instances[0].InstanceId" --output text

aws ec2 wait instance-running --region $Region --instance-ids $InstanceId
$PublicIp = aws ec2 describe-instances --region $Region --instance-ids $InstanceId --query "Reservations[0].Instances[0].PublicIpAddress" --output text

Write-Host "SUCCESS!"
Write-Host "Instance ID: $InstanceId"
Write-Host "Frontend URL (Nginx):   http://$PublicIp"
Write-Host "Frontend URL (Express): http://$PublicIp:3000"
Write-Host "Backend URL (Flask):    http://$PublicIp:5000/health"
Write-Host ""
Write-Host "COST TIP: Stop instance when not in use:"
Write-Host "  aws ec2 stop-instances --region $Region --instance-ids $InstanceId"
