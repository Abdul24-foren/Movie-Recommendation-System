# CineMatch — Movie Recommendation System

A responsive movie-discovery website backed by a Python Flask REST API. It includes title search, genre-based content filtering, ratings, movie details, Docker packaging, Jenkins CI/CD, Terraform AWS infrastructure, S3 poster storage behind CloudFront, and CloudWatch monitoring.

> **Recommendation method:** this project uses transparent genre matching over a JSON dataset. It does not train or claim to use a machine-learning model.

## Features

- Browse 30+ movies across multiple genres.
- Search titles without a page reload.
- Filter by genre and view movie details.
- Browse top-rated movies.
- Flask JSON REST API with validation and useful HTTP errors.
- Responsive cinematic dark UI using plain HTML, CSS and JavaScript.
- Docker Compose local deployment.
- Jenkins pipeline for test, image build/push, EC2 deployment and verification.
- Terraform-managed VPC, subnet, routes, security group, EC2, IAM role, private S3 bucket, CloudFront origin access control, CloudWatch log group, alarm and dashboard.

## Technology

| Area | Technology |
|---|---|
| Frontend | HTML5, CSS3, Vanilla JavaScript |
| Backend | Python 3.12, Flask, Flask-CORS, Gunicorn |
| Dataset | JSON |
| Testing | pytest, curl, Postman |
| Containers | Docker, Docker Compose, Docker Hub |
| CI/CD | Jenkins |
| Infrastructure | Terraform, AWS |
| Cloud | EC2 Ubuntu, S3, IAM, CloudFront, CloudWatch |

## Architecture

```mermaid
flowchart LR
  U[User Browser] --> N[Nginx Frontend]
  N -->|/api/*| F[Flask REST API]
  F --> J[(movies.json)]
  N -->|Poster URLs| CF[CloudFront]
  CF --> S3[(Private S3 Bucket)]
  G[GitHub] --> JN[Jenkins]
  JN --> T[Tests]
  T --> D[Docker Hub]
  D --> EC2[Ubuntu EC2]
  TF[Terraform] --> AWS[AWS VPC, EC2, IAM, S3, CloudWatch]
  AWS --> EC2
  EC2 --> CW[CloudWatch]
```

## Folder structure

```text
Movie-Recommendation-System/
├── backend/
│   ├── app.py
│   ├── movies.json
│   ├── requirements.txt
│   ├── Dockerfile
│   ├── upload_posters_to_s3.py
│   └── tests/test_api.py
├── frontend/
│   ├── index.html
│   ├── style.css
│   ├── script.js
│   ├── Dockerfile
│   └── nginx.conf
├── nginx/default.conf
├── terraform/
│   ├── provider.tf
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   └── user_data.sh.tftpl
├── jenkins/Jenkinsfile
├── docs/
├── screenshots/
├── docker-compose.yml
├── .env.example
├── .gitignore
├── .dockerignore
└── README.md
```

## Run locally (recommended)

Requirements: Python 3.10+ for direct backend execution, or Docker Desktop with Docker Compose.

### Option A — Docker Compose

From the project root:

```bash
docker compose up --build -d
docker compose ps
```

Open **http://localhost:8080**. The frontend Nginx container proxies `/api/` to the Flask backend. Check:

```bash
curl http://localhost:8080/api/health
curl http://localhost:8080/api/movies
```

Stop:

```bash
docker compose down
```

### Option B — Run the backend and frontend separately

Terminal 1:

```bash
cd backend
python -m venv .venv
# Windows PowerShell: .venv\Scripts\Activate.ps1
# macOS/Linux: source .venv/bin/activate
pip install -r requirements.txt
python app.py
```

Terminal 2 (from the project root):

```bash
python -m http.server 8080 --directory frontend
```

For this split local mode, open `frontend/script.js` and temporarily set `API_BASE` to `http://127.0.0.1:5000` (or add `window.MOVIE_API_BASE = "http://127.0.0.1:5000"` before `script.js` in `index.html`). Flask CORS is enabled for local development. Restore the default `/api` value for Docker Compose and production.

## REST API

All endpoints return JSON.

| Method | Endpoint | Purpose |
|---|---|---|
| GET | `/` | API status |
| GET | `/health` | Health and dataset count |
| GET | `/movies` | All movies |
| GET | `/movie/1` | Movie by numeric ID |
| GET | `/recommend/Drama` | Genre-based matches |
| GET | `/search?q=matrix` | Case-insensitive title search |
| GET | `/genres` | Available genres |
| GET | `/top-rated?limit=10` | Highest-rated movies; limit 1–100 |

Example:

```bash
curl http://localhost:5000/recommend/Drama
curl "http://localhost:5000/search?q=dark"
curl "http://localhost:5000/top-rated?limit=5"
```

Expected error behavior:
- Unknown movie ID: `404`.
- Unknown genre: `404` with available genres.
- Missing search query: `400`.
- Empty search result: `200` with `count: 0` and an empty `movies` array.
- Invalid top-rated limit: `400`.

### Postman

Create a collection with the eight GET routes above. For a local Flask process, use `http://localhost:5000`; for Compose, use `http://localhost:8080/api`. Check status codes, JSON content type, response shape and invalid inputs.

## Tests

```bash
cd backend
python -m venv .venv
# activate the environment, then:
pip install -r requirements.txt
python -m pytest -q
```

The included tests cover status/health, dataset schema, movie lookup, genre recommendations, search validation, genres and rating order.

## Docker

Build and run the backend image:

```bash
docker build -t movie-recommendation-backend:local ./backend
docker run --rm -p 5000:5000 movie-recommendation-backend:local
```

Build the frontend image from the repository root:

```bash
docker build -f frontend/Dockerfile -t movie-recommendation-frontend:local .
```

For the complete local application, use Docker Compose as described above.

## Git and GitHub

```bash
git init
git branch -M main
git add .
git commit -m "Initial movie recommendation system"
git branch development
git remote add origin https://github.com/YOUR_USERNAME/Movie-Recommendation-System.git
git push -u origin main
git push -u origin development
```

Create the GitHub repository first. Never commit `.env`, AWS credentials, SSH private keys, Terraform state, or `terraform.tfvars`.

## Jenkins CI/CD

The pipeline file is `jenkins/Jenkinsfile`. Configure a Jenkins Pipeline job to use this repository and set the script path to `jenkins/Jenkinsfile`.

Required Jenkins setup:
1. Install Git, Pipeline, Credentials Binding and SSH Agent/SSH Credentials plugins.
2. Ensure the Jenkins agent has Python 3, Docker CLI/daemon access and `curl`.
3. Add a username/password credential with ID `dockerhub-credentials` (Docker Hub username and access token).
4. Add an SSH private-key credential with ID `aws-ec2-ssh-key` for the Ubuntu EC2 user.
5. Define Jenkins environment variables `DOCKERHUB_USERNAME` and `EC2_HOST` (EC2 public IP or DNS).
6. Ensure the EC2 security group allows SSH only from the Jenkins agent's fixed public IP. Port 8080 must be reachable for the application.
7. Configure a GitHub webhook to the Jenkins endpoint if the Jenkins controller is publicly reachable, otherwise use polling or your organization's webhook relay.

Pipeline stages: checkout, Python dependency installation and pytest, backend/frontend Docker builds, Docker Hub push, main-branch deployment over SSH, and HTTP verification. The pipeline deploys only after successful build/test and image push.

## Terraform and AWS

**Terraform provisions billable AWS resources.** Review the plan and expected costs before applying. This project does not run `terraform apply` automatically.

Requirements: Terraform 1.5+, AWS CLI, an AWS account and credentials configured through an AWS profile or environment-based credential chain. Do not place access keys in `.tf` files.

From `terraform/`:

```bash
cp terraform.tfvars.example terraform.tfvars
```

Create `terraform/terraform.tfvars` with your own values (the example file is supplied):

```hcl
aws_region             = "ap-south-1"
key_name               = "your-existing-ec2-keypair"
allowed_ssh_cidr       = "YOUR_PUBLIC_IP/32"
app_port               = 8080
dockerhub_image        = "YOUR_DOCKERHUB_USER/movie-recommendation-backend:latest"
dockerhub_frontend_image = "YOUR_DOCKERHUB_USER/movie-recommendation-frontend:latest"
```

Then:

```bash
terraform init
terraform fmt -recursive
terraform validate
terraform plan
terraform apply
terraform output
```

The key pair must already exist in the selected AWS region. The Docker Hub images should be public for this bootstrap flow. For private images, configure a secure runtime secret mechanism such as AWS Secrets Manager/SSM rather than embedding a token in Terraform user data/state.

Terraform creates a VPC, public subnet, internet gateway, route table, security group, Ubuntu EC2 instance, EC2 IAM role/profile, private encrypted S3 bucket, CloudFront distribution with origin access control, CloudWatch log group, CPU alarm and dashboard. SSH ingress is restricted to `allowed_ssh_cidr`; the app port is public. For production, put the app behind HTTPS with a domain and TLS certificate, and consider an Application Load Balancer/WAF.

After apply, open the `application_url` output. EC2 bootstrap installs Docker and the CloudWatch Agent, pulls both images and starts containers. User data runs on first boot; check `/var/log/cloud-init-output.log` and `/var/log/movie-app-bootstrap.log` if initialization fails.

Destroy resources when finished:

```bash
terraform destroy
```

S3 bucket destruction can fail if objects remain; remove poster objects deliberately before destroying. Terraform state can contain infrastructure metadata and must be kept private.

## S3 poster storage

The S3 bucket is private. CloudFront serves uploaded poster objects publicly over HTTPS while the bucket remains private. The EC2 instance role has read/list access; the uploader should run under an AWS identity with `s3:PutObject` permission for the poster prefix.

1. Obtain the bucket name and CloudFront domain from `terraform output`.
2. Put poster image files in a local directory, named by movie ID, e.g. `1.jpg`, `2.png`.
3. Install backend dependencies and run:

```bash
cd backend
python upload_posters_to_s3.py \
  --bucket YOUR_BUCKET_NAME \
  --directory ../poster-assets \
  --region ap-south-1 \
  --cloudfront-domain YOUR_CLOUDFRONT_DOMAIN
```

The script uploads matching files under `posters/`, updates `movies.json` with CloudFront URLs and leaves movies without a local image unchanged. Rebuild and push the backend image, then redeploy it so the updated dataset is used. The initial sample dataset uses remote TMDB image CDN URLs until you upload your own poster assets. Ensure you have rights to use any poster images you upload.

## CloudWatch monitoring

- EC2 CPU utilization alarm: 80% average over two 5-minute periods.
- CloudWatch dashboard: EC2 CPU graph.
- CloudWatch Agent: memory and root-disk percentage metrics under `MovieRecommendationSystem`.
- Bootstrap log: `/movie-recommendation-system/application`, stream named with the EC2 instance ID.
- EC2 standard metrics are available in the `AWS/EC2` namespace.

The EC2 IAM role grants CloudWatch metric/log publishing permissions. Confirm agent status on the instance:

```bash
sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl -a status
sudo tail -n 100 /var/log/movie-app-bootstrap.log
```

## Troubleshooting

- **Frontend says API unavailable:** verify containers with `docker compose ps` and logs with `docker compose logs backend frontend`. Check Nginx `/api/` proxy configuration.
- **Port already in use:** set `APP_PORT=8081` in `.env` or stop the conflicting process.
- **Poster missing:** verify URL, object key and CloudFront distribution; check the image source and browser network console.
- **Terraform SSH validation:** `allowed_ssh_cidr` must be your public IPv4 address with `/32`, not `0.0.0.0/0`.
- **EC2 app not responding:** inspect cloud-init/bootstrap logs, EC2 security group rules, container status and Docker logs.
- **Jenkins SSH fails:** verify Jenkins credential ID, Ubuntu username, EC2 key pair and restricted SSH ingress.
- **Docker Hub push fails:** verify Jenkins credential and Docker Hub repository permissions.
- **Terraform destroy fails for S3:** empty the bucket contents first; the bucket is intentionally not force-destroyed.

## Project limitations and deployment notes

- This is a genre-based content-filtering demo, not personalized collaborative filtering or ML.
- Sample movie metadata/ratings are static JSON data. Poster URLs are remote sample URLs until replaced with your own S3 assets.
- AWS infrastructure, Docker Hub publication, Jenkins execution, GitHub repository creation and live EC2 deployment require your accounts, credentials, network access and explicit execution. They are configured/documented here but are not claimed as completed by generating this source archive.
