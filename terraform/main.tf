data "aws_availability_zones" "available" { state = "available" }
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]
  filter { name = "name"
  values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"] }
  filter { name = "architecture"
  values = ["x86_64"] }
  filter { name = "virtualization-type"
  values = ["hvm"] }
}

resource "aws_vpc" "main" {
  cidr_block = "10.40.0.0/16"
  enable_dns_support = true
  enable_dns_hostnames = true
  tags = { Name = "${var.project_name}-vpc" }
}
resource "aws_subnet" "public" {
  vpc_id = aws_vpc.main.id
  cidr_block = "10.40.1.0/24"
  availability_zone = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true
  tags = { Name = "${var.project_name}-public-subnet" }
}
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  tags = { Name = "${var.project_name}-igw" }
}
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  route { cidr_block = "0.0.0.0/0"
  gateway_id = aws_internet_gateway.main.id }
  tags = { Name = "${var.project_name}-public-rt" }
}
resource "aws_route_table_association" "public" {
  subnet_id = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}
resource "aws_security_group" "app" {
  name = "${var.project_name}-sg"
  description = "HTTP app and restricted SSH access"
  vpc_id = aws_vpc.main.id
  ingress { description = "SSH from administrator CIDR"
  from_port = 22
  to_port = 22
  protocol = "tcp"
  cidr_blocks = [var.allowed_ssh_cidr] }
  ingress { description = "Movie app"
  from_port = var.app_port
  to_port = var.app_port
  protocol = "tcp"
  cidr_blocks = ["0.0.0.0/0"] }
  egress { from_port = 0
  to_port = 0
  protocol = "-1"
  cidr_blocks = ["0.0.0.0/0"] }
  tags = { Name = "${var.project_name}-sg" }
}
resource "aws_s3_bucket" "posters" {
  bucket_prefix = "${var.project_name}-posters-"
  force_destroy = false
  tags = { Name = "${var.project_name}-posters" }
}
resource "aws_s3_bucket_public_access_block" "posters" {
  bucket = aws_s3_bucket.posters.id
  block_public_acls = true
  block_public_policy = true
  ignore_public_acls = true
  restrict_public_buckets = true
}
resource "aws_s3_bucket_server_side_encryption_configuration" "posters" {
  bucket = aws_s3_bucket.posters.id
  rule { apply_server_side_encryption_by_default { sse_algorithm = "AES256" } }
}
resource "aws_iam_role" "ec2" {
  name = "${var.project_name}-ec2-role"
  assume_role_policy = jsonencode({ Version = "2012-10-17", Statement = [{ Effect = "Allow", Principal = { Service = "ec2.amazonaws.com" }, Action = "sts:AssumeRole" }] })
}
resource "aws_iam_role_policy" "ec2" {
  name = "${var.project_name}-s3-cloudwatch"
  role = aws_iam_role.ec2.id
  policy = jsonencode({ Version = "2012-10-17", Statement = [
    { Effect = "Allow", Action = ["s3:GetObject","s3:ListBucket"], Resource = [aws_s3_bucket.posters.arn, "${aws_s3_bucket.posters.arn}/*"] },
    { Effect = "Allow", Action = ["cloudwatch:PutMetricData","logs:CreateLogGroup","logs:CreateLogStream","logs:PutLogEvents","logs:DescribeLogStreams"], Resource = "*" }
  ] })
}
resource "aws_iam_instance_profile" "ec2" {
  name = "${var.project_name}-instance-profile"
  role = aws_iam_role.ec2.name
}
resource "aws_instance" "app" {
  ami = data.aws_ami.ubuntu.id
  instance_type = var.instance_type
  subnet_id = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.app.id]
  key_name = var.key_name
  iam_instance_profile = aws_iam_instance_profile.ec2.name
  user_data = templatefile("${path.module}/user_data.sh.tftpl", {
    image = var.dockerhub_image
    frontend_image = var.dockerhub_frontend_image
    app_port = var.app_port
    s3_bucket = aws_s3_bucket.posters.bucket
    aws_region = var.aws_region
  })
  user_data_replace_on_change = true
  root_block_device { volume_size = 12
  volume_type = "gp3"
  encrypted = true }
  metadata_options { http_tokens = "required" }
  tags = { Name = "${var.project_name}-ec2" }
}
resource "aws_cloudwatch_log_group" "app" {
  name = "/${var.project_name}/application"
  retention_in_days = 30
}
resource "aws_cloudwatch_metric_alarm" "cpu" {
  alarm_name = "${var.project_name}-high-cpu"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods = 2
  metric_name = "CPUUtilization"
  namespace = "AWS/EC2"
  period = 300
  statistic = "Average"
  threshold = 80
  alarm_description = "EC2 CPU utilization is above 80% for two periods."
  dimensions = { InstanceId = aws_instance.app.id }
}

resource "aws_cloudfront_origin_access_control" "posters" {
  name = "${var.project_name}-poster-oac"
  description = "Private S3 poster access through CloudFront"
  origin_access_control_origin_type = "s3"
  signing_behavior = "always"
  signing_protocol = "sigv4"
}
resource "aws_cloudfront_distribution" "posters" {
  enabled = true
  comment = "${var.project_name} movie posters"
  default_root_object = "index.html"
  origin {
    domain_name = aws_s3_bucket.posters.bucket_regional_domain_name
    origin_id = "poster-s3-origin"
    origin_access_control_id = aws_cloudfront_origin_access_control.posters.id
  }
  default_cache_behavior {
    allowed_methods = ["GET", "HEAD", "OPTIONS"]
    cached_methods = ["GET", "HEAD"]
    target_origin_id = "poster-s3-origin"
    viewer_protocol_policy = "redirect-to-https"
    forwarded_values { query_string = false
  cookies { forward = "none" } }
  }
  restrictions { geo_restriction { restriction_type = "none" } }
  viewer_certificate { cloudfront_default_certificate = true }
}
resource "aws_s3_bucket_policy" "posters" {
  bucket = aws_s3_bucket.posters.id
  policy = jsonencode({
    Version = "2012-10-17",
    Statement = [{
      Sid = "AllowCloudFrontReadOnly",
      Effect = "Allow",
      Principal = { Service = "cloudfront.amazonaws.com" },
      Action = "s3:GetObject",
      Resource = "${aws_s3_bucket.posters.arn}/*",
      Condition = { StringEquals = { "AWS:SourceArn" = aws_cloudfront_distribution.posters.arn } }
    }]
  })
}
resource "aws_cloudwatch_dashboard" "main" {
  dashboard_name = "${var.project_name}-dashboard"
  dashboard_body = jsonencode({
    widgets = [{
      type = "metric", x = 0, y = 0, width = 12, height = 6,
      properties = {
        metrics = [["AWS/EC2", "CPUUtilization", "InstanceId", aws_instance.app.id]],
        period = 300, stat = "Average", region = var.aws_region, title = "EC2 CPU utilization"
      }
    }]
  })
}
