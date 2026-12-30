# AWS Deployment Assignment — Full-Stack Flask + Express

**Student / Author:** Gajjala Shivani Reddy  
**Assignment:** Tutedude DevOps — AWS Deployment  
**GitHub Repository (Base App):** https://github.com/GajjalaShivaniReddy/docker-fullstack-assignment  
**Docker Hub Images (Already Built & Pushed):**
- Backend: `shiva0410/docker-shivani-backend:latest` (https://hub.docker.com/r/shiva0410/docker-shivani-backend)
- Frontend: `shiva0410/docker-shivani-frontend:latest` (https://hub.docker.com/r/shiva0410/docker-shivani-frontend)

## Project Structure

```text
AWS_Shivani/
├── backend/                          # Flask REST API (:5000) + Dockerfile
├── frontend/                         # Node.js/Express UI & proxy (:3000) + Dockerfile
├── docker-compose.yaml               # Local container orchestration reference
├── aws/
│   ├── task1-single-ec2/
│   │   ├── user-data.sh              # Installs Node 20, Python 3, systemd units & Nginx
│   │   └── deploy-single-ec2.ps1     # Launches Free Tier EC2 + SG (22, 80, 3000, 5000)
│   ├── task2-separate-ec2/
│   │   ├── backend-user-data.sh      # Dedicated Flask EC2 (:5000)
│   │   ├── frontend-user-data.sh     # Dedicated Express EC2 (:3000 -> Private IP:5000)
│   │   └── deploy-separate-ec2.ps1   # Launches 2 EC2s with least-privilege SG chaining
│   ├── task3-ecr-ecs-vpc/
│   │   ├── ecs-backend-task-def.json # ECS Fargate task definition (Flask + CloudWatch)
│   │   ├── ecs-frontend-task-def.json# ECS Fargate task definition (Express + Cloud Map DNS)
│   │   └── deploy-ecs-fargate.ps1    # Creates ECR, VPC, subnets, IGW, RT, SGs, ECS & DNS
│   └── cleanup-cost-control.ps1      # Stops EC2 instances & scales ECS desired count to 0
├── screenshots/
├── .gitignore
├── README.md
├── REPO_AND_DEPLOYMENT_LINKS.txt
└── AWS_Shivani_Documentation.docx
```

## Three AWS Deployment Configurations

1. **Task 1 — Single Amazon EC2 Instance**  
   Both Flask (`:5000`) and Express (`:3000`) run on one Ubuntu 24.04 Free Tier instance managed by `systemd`, behind Nginx (`:80`). Run `aws/task1-single-ec2/deploy-single-ec2.ps1`.
2. **Task 2 — Separate EC2 Instances**  
   Flask runs on EC2 #1 and Express runs on EC2 #2. The Express frontend connects to Flask over the **Private IP** inside the VPC, and the Backend Security Group restricts port `5000` strictly to the **Frontend Security Group**. Run `aws/task2-separate-ec2/deploy-separate-ec2.ps1`.
3. **Task 3 — Docker Containers on AWS ECR, ECS Fargate & Custom VPC**  
   Creates a custom VPC (`10.0.0.0/16`), two public subnets (`10.0.1.0/24`, `10.0.2.0/24`), Internet Gateway, route table, least-privilege security groups, ECR repositories, ECS Fargate cluster & services, CloudWatch Logs, and AWS Cloud Map private DNS (`backend.shivani.local:5000`). Run `aws/task3-ecr-ecs-vpc/deploy-ecs-fargate.ps1`.

## Cost Control (Important)

Stop EC2 instances and scale ECS services down to `0` whenever you are not actively testing:

```powershell
.\aws\cleanup-cost-control.ps1 -Region ap-south-1
```
