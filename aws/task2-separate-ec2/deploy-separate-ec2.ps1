# Task 2: Launch Separate EC2 Instances (Backend + Frontend)
param(
  [string]$Region = "ap-south-1",
  [string]$KeyName = "shivani-aws-key",
  [string]$InstanceType = "t3.micro"
)

$ErrorActionPreference = "Stop"

$VpcId = aws ec2 describe-vpcs --region $Region --filters "Name=isDefault,Values=true" --query "Vpcs[0].VpcId" --output text
$AmiId = aws ec2 describe-images --region $Region --owners 099720109477 `
  --filters "Name=name,Values=ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*" "Name=state,Values=available" `
  --query "sort_by(Images, &CreationDate)[-1].ImageId" --output text

# 1. Security Groups (Least Privilege: Backend port 5000 ONLY allows Frontend SG!)
$FrontendSg = aws ec2 create-security-group --region $Region --group-name "aws-shivani-frontend-sg" `
  --description "Public SG for Express frontend EC2" --vpc-id $VpcId --query "GroupId" --output text
aws ec2 authorize-security-group-ingress --region $Region --group-id $FrontendSg --protocol tcp --port 22   --cidr 0.0.0.0/0 | Out-Null
aws ec2 authorize-security-group-ingress --region $Region --group-id $FrontendSg --protocol tcp --port 80   --cidr 0.0.0.0/0 | Out-Null
aws ec2 authorize-security-group-ingress --region $Region --group-id $FrontendSg --protocol tcp --port 3000 --cidr 0.0.0.0/0 | Out-Null

$BackendSg = aws ec2 create-security-group --region $Region --group-name "aws-shivani-backend-sg" `
  --description "Restricted SG for Flask backend EC2 (allows 5000 from frontend SG)" --vpc-id $VpcId --query "GroupId" --output text
aws ec2 authorize-security-group-ingress --region $Region --group-id $BackendSg --protocol tcp --port 22 --cidr 0.0.0.0/0 | Out-Null
aws ec2 authorize-security-group-ingress --region $Region --group-id $BackendSg --protocol tcp --port 5000 --source-group $FrontendSg | Out-Null

# 2. Launch Backend EC2
$BackendUd = Join-Path $PSScriptRoot "backend-user-data.sh"
$BackendId = aws ec2 run-instances --region $Region --image-id $AmiId --instance-type $InstanceType `
  --key-name $KeyName --security-group-ids $BackendSg --user-data "file://$BackendUd" `
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=Shivani-Flask-Backend-EC2}]" `
  --query "Instances[0].InstanceId" --output text

aws ec2 wait instance-running --region $Region --instance-ids $BackendId
$BackendPrivateIp = aws ec2 describe-instances --region $Region --instance-ids $BackendId --query "Reservations[0].Instances[0].PrivateIpAddress" --output text

# 3. Inject Backend Private IP into Frontend User Data and launch Frontend EC2
$TempFrontendUd = Join-Path $env:TEMP "frontend-user-data-rendered.sh"
(Get-Content (Join-Path $PSScriptRoot "frontend-user-data.sh") -Raw) -replace "__BACKEND_PRIVATE_IP__", $BackendPrivateIp | Set-Content -Path $TempFrontendUd -Encoding UTF8

$FrontendId = aws ec2 run-instances --region $Region --image-id $AmiId --instance-type $InstanceType `
  --key-name $KeyName --security-group-ids $FrontendSg --user-data "file://$TempFrontendUd" `
  --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=Shivani-Express-Frontend-EC2}]" `
  --query "Instances[0].InstanceId" --output text

aws ec2 wait instance-running --region $Region --instance-ids $FrontendId
$FrontendPublicIp = aws ec2 describe-instances --region $Region --instance-ids $FrontendId --query "Reservations[0].Instances[0].PublicIpAddress" --output text

Write-Host "SUCCESS!"
Write-Host "Backend EC2 ID:  $BackendId  (Private IP: $BackendPrivateIp)"
Write-Host "Frontend EC2 ID: $FrontendId (Public IP:  $FrontendPublicIp)"
Write-Host "App URL:         http://$FrontendPublicIp"
Write-Host ""
Write-Host "COST TIP: Stop BOTH instances when not in use:"
Write-Host "  aws ec2 stop-instances --region $Region --instance-ids $BackendId $FrontendId"
