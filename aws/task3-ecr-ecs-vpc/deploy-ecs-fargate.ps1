# Task 3: Deploy Docker Containers on AWS using ECR, ECS Fargate, Custom VPC & Cloud Map
param(
  [string]$Region = "ap-south-1"
)

$ErrorActionPreference = "Stop"

$AccountId = aws sts get-caller-identity --query "Account" --output text
$EcrBase = "$AccountId.dkr.ecr.$Region.amazonaws.com"
$BackendRepo = "shivani-flask-backend"
$FrontendRepo = "shivani-express-frontend"
$ClusterName = "shivani-fullstack-cluster"

Write-Host "1. Creating ECR repositories..."
aws ecr create-repository --region $Region --repository-name $BackendRepo  2>$null | Out-Null
aws ecr create-repository --region $Region --repository-name $FrontendRepo 2>$null | Out-Null

Write-Host "2. Logging Docker in to ECR and pushing images..."
aws ecr get-login-password --region $Region | docker login --username AWS --password-stdin $EcrBase

$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot "..\..")).Path
docker build -t "${BackendRepo}:latest"  (Join-Path $ProjectRoot "backend")
docker build -t "${FrontendRepo}:latest" (Join-Path $ProjectRoot "frontend")

docker tag "${BackendRepo}:latest"  "$EcrBase/${BackendRepo}:latest"
docker tag "${FrontendRepo}:latest" "$EcrBase/${FrontendRepo}:latest"

docker push "$EcrBase/${BackendRepo}:latest"
docker push "$EcrBase/${FrontendRepo}:latest"

Write-Host "3. Creating Custom VPC (10.0.0.0/16), 2 Public Subnets, Internet Gateway & Route Table..."
$VpcId = aws ec2 create-vpc --region $Region --cidr-block 10.0.0.0/16 --query "Vpc.VpcId" --output text
aws ec2 modify-vpc-attribute --region $Region --vpc-id $VpcId --enable-dns-support "{\"Value\":true}"
aws ec2 modify-vpc-attribute --region $Region --vpc-id $VpcId --enable-dns-hostnames "{\"Value\":true}"
aws ec2 create-tags --region $Region --resources $VpcId --tags "Key=Name,Value=shivani-ecs-vpc"

$IgwId = aws ec2 create-internet-gateway --region $Region --query "InternetGateway.InternetGatewayId" --output text
aws ec2 attach-internet-gateway --region $Region --vpc-id $VpcId --internet-gateway-id $IgwId

$Subnet1 = aws ec2 create-subnet --region $Region --vpc-id $VpcId --cidr-block 10.0.1.0/24 --availability-zone "${Region}a" --query "Subnet.SubnetId" --output text
$Subnet2 = aws ec2 create-subnet --region $Region --vpc-id $VpcId --cidr-block 10.0.2.0/24 --availability-zone "${Region}b" --query "Subnet.SubnetId" --output text
aws ec2 modify-subnet-attribute --region $Region --subnet-id $Subnet1 --map-public-ip-on-launch
aws ec2 modify-subnet-attribute --region $Region --subnet-id $Subnet2 --map-public-ip-on-launch

$RtId = aws ec2 create-route-table --region $Region --vpc-id $VpcId --query "RouteTable.RouteTableId" --output text
aws ec2 create-route --region $Region --route-table-id $RtId --destination-cidr-block 0.0.0.0/0 --gateway-id $IgwId | Out-Null
aws ec2 associate-route-table --region $Region --route-table-id $RtId --subnet-id $Subnet1 | Out-Null
aws ec2 associate-route-table --region $Region --route-table-id $RtId --subnet-id $Subnet2 | Out-Null

Write-Host "4. Creating Security Groups (Frontend :3000 public; Backend :5000 from Frontend SG only)..."
$FeSg = aws ec2 create-security-group --region $Region --group-name "shivani-ecs-fe-sg" --description "ECS Frontend SG" --vpc-id $VpcId --query "GroupId" --output text
aws ec2 authorize-security-group-ingress --region $Region --group-id $FeSg --protocol tcp --port 3000 --cidr 0.0.0.0/0 | Out-Null

$BeSg = aws ec2 create-security-group --region $Region --group-name "shivani-ecs-be-sg" --description "ECS Backend SG" --vpc-id $VpcId --query "GroupId" --output text
aws ec2 authorize-security-group-ingress --region $Region --group-id $BeSg --protocol tcp --port 5000 --source-group $FeSg | Out-Null

Write-Host "5. Creating ECS Cluster & Cloud Map Private DNS namespace (shivani.local)..."
aws ecs create-cluster --region $Region --cluster-name $ClusterName | Out-Null
$NamespaceId = aws servicediscovery create-private-dns-namespace --region $Region --name "shivani.local" --vpc $VpcId --query "OperationId" --output text
Start-Sleep -Seconds 15
$NsId = aws servicediscovery list-namespaces --region $Region --query "Namespaces[?Name=='shivani.local'].Id | [0]" --output text
$SvcRegArn = aws servicediscovery create-service --region $Region --name "backend" `
  --dns-config "NamespaceId=$NsId,DnsRecords=[{Type=A,TTL=10}]" `
  --health-check-custom-config "FailureThreshold=1" --query "Service.Arn" --output text

Write-Host "6. Registering ECS Fargate Task Definitions..."
$BeTaskFile = Join-Path $env:TEMP "ecs-be-rendered.json"
$FeTaskFile = Join-Path $env:TEMP "ecs-fe-rendered.json"
(Get-Content (Join-Path $PSScriptRoot "ecs-backend-task-def.json") -Raw)  -replace "<AWS_ACCOUNT_ID>", $AccountId -replace "<AWS_REGION>", $Region | Set-Content $BeTaskFile -Encoding UTF8
(Get-Content (Join-Path $PSScriptRoot "ecs-frontend-task-def.json") -Raw) -replace "<AWS_ACCOUNT_ID>", $AccountId -replace "<AWS_REGION>", $Region | Set-Content $FeTaskFile -Encoding UTF8

aws ecs register-task-definition --region $Region --cli-input-json "file://$BeTaskFile" | Out-Null
aws ecs register-task-definition --region $Region --cli-input-json "file://$FeTaskFile" | Out-Null

Write-Host "7. Launching ECS Services (Fargate)..."
aws ecs create-service --region $Region --cluster $ClusterName --service-name "flask-backend-service" `
  --task-definition "shivani-flask-backend-task" --desired-count 1 --launch-type FARGATE `
  --network-configuration "awsvpcConfiguration={subnets=[$Subnet1,$Subnet2],securityGroups=[$BeSg],assignPublicIp=ENABLED}" `
  --service-registries "registryArn=$SvcRegArn" | Out-Null

aws ecs create-service --region $Region --cluster $ClusterName --service-name "express-frontend-service" `
  --task-definition "shivani-express-frontend-task" --desired-count 1 --launch-type FARGATE `
  --network-configuration "awsvpcConfiguration={subnets=[$Subnet1,$Subnet2],securityGroups=[$FeSg],assignPublicIp=ENABLED}" | Out-Null

Write-Host "DONE! Retrieve Frontend Task Public IP in ECS Console -> Clusters -> $ClusterName -> Tasks, then visit http://<PUBLIC_IP>:3000"
Write-Host ""
Write-Host "COST TIP: Scale services down to 0 when not testing:"
Write-Host "  aws ecs update-service --region $Region --cluster $ClusterName --service flask-backend-service --desired-count 0"
Write-Host "  aws ecs update-service --region $Region --cluster $ClusterName --service express-frontend-service --desired-count 0"
