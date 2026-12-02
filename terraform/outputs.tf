output "application_url" { value = "http://${aws_instance.app.public_ip}:${var.app_port}" }
output "ec2_public_ip" { value = aws_instance.app.public_ip }
output "poster_bucket_name" { value = aws_s3_bucket.posters.bucket }
output "cloudwatch_log_group" { value = aws_cloudwatch_log_group.app.name }

output "poster_cloudfront_domain" { value = aws_cloudfront_distribution.posters.domain_name }
output "cloudwatch_dashboard_name" { value = aws_cloudwatch_dashboard.main.dashboard_name }
