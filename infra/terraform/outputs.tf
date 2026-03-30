output "ec2_public_ip" {
  description = "Elastic IP of the fitness platform EC2"
  value       = aws_eip.fitness.public_ip
}

output "cloudfront_url" {
  description = "CloudFront HTTPS URL for the fitness platform"
  value       = "https://${aws_cloudfront_distribution.fitness.domain_name}"
}

output "secret_arn" {
  description = "Secrets Manager ARN for fitness credentials"
  value       = aws_secretsmanager_secret.fitness_credentials.arn
}

output "ssm_strava_tokens" {
  description = "SSM parameter path for Strava tokens"
  value       = aws_ssm_parameter.strava_tokens.name
}

output "backup_bucket" {
  description = "S3 bucket for DB backups"
  value       = aws_s3_bucket.backup.id
}
