# =============================================================================
# Fitness Platform Infrastructure
# Imports existing manually-created resources + adds Secrets Manager, SSM, EIP
# =============================================================================

# --- Security Group (IMPORT: sg-0e49b5f43a61ad07e) ---

resource "aws_security_group" "fitness" {
  name        = "fitness-web-sg"
  description = "Fitness app web access"
  vpc_id      = "vpc-07064fdb2ecc01d57"

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.ssh_allowed_cidr]
  }

  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "All outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "fitness-web-sg"
  }
}

# --- IAM Role (IMPORT: fitness-ec2-ssm-role) ---

resource "aws_iam_role" "fitness" {
  name = "fitness-ec2-ssm-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "fitness_ssm" {
  role       = aws_iam_role.fitness.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "fitness" {
  name = "fitness-ec2-ssm-profile"
  role = aws_iam_role.fitness.name
}

# --- Additional IAM policy: Secrets Manager + SSM + S3 backup ---

data "aws_iam_policy_document" "fitness_secrets" {
  statement {
    sid    = "ReadSecrets"
    effect = "Allow"
    actions = [
      "secretsmanager:GetSecretValue",
    ]
    resources = [aws_secretsmanager_secret.fitness_credentials.arn]
  }

  statement {
    sid    = "ReadWriteStravaTokens"
    effect = "Allow"
    actions = [
      "ssm:GetParameter",
      "ssm:PutParameter",
    ]
    resources = [aws_ssm_parameter.strava_tokens.arn]
  }

  statement {
    sid    = "WriteBackups"
    effect = "Allow"
    actions = [
      "s3:PutObject",
      "s3:GetObject",
      "s3:ListBucket",
    ]
    resources = [
      aws_s3_bucket.backup.arn,
      "${aws_s3_bucket.backup.arn}/*",
    ]
  }
}

resource "aws_iam_role_policy" "fitness_secrets" {
  name   = "fitness-secrets-and-backup"
  role   = aws_iam_role.fitness.id
  policy = data.aws_iam_policy_document.fitness_secrets.json
}

# --- EC2 Instance (IMPORT: i-00f7e0a129648cdf2) ---

resource "aws_instance" "fitness" {
  ami                    = "ami-0737d2d50c7fece1b"
  instance_type          = "t3.micro"
  subnet_id              = "subnet-0faf0f70ee483264b"
  vpc_security_group_ids = [aws_security_group.fitness.id]
  iam_instance_profile   = aws_iam_instance_profile.fitness.name

  tags = {
    Name = "fitness-app-dev"
  }

  lifecycle {
    ignore_changes = [
      ami,
      user_data,
      user_data_base64,
      root_block_device,
      ebs_block_device,
      credit_specification,
    ]
  }
}

# --- Elastic IP (NEW — stable public address) ---

resource "aws_eip" "fitness" {
  instance = aws_instance.fitness.id

  tags = {
    Name = "fitness-platform"
  }
}

# --- Secrets Manager: JWT + Strava client credentials ---

resource "aws_secretsmanager_secret" "fitness_credentials" {
  name        = "fitness-platform/credentials"
  description = "JWT secret and Strava OAuth client credentials"
}

resource "aws_secretsmanager_secret_version" "fitness_credentials" {
  secret_id = aws_secretsmanager_secret.fitness_credentials.id
  secret_string = jsonencode({
    jwt_secret           = "PLACEHOLDER"
    strava_client_id     = "PLACEHOLDER"
    strava_client_secret = "PLACEHOLDER"
  })

  lifecycle {
    ignore_changes = [secret_string]
  }
}

# --- SSM Parameter: Strava OAuth tokens (app manages refresh) ---

resource "aws_ssm_parameter" "strava_tokens" {
  name        = "/fitness-platform/strava-tokens"
  description = "Strava OAuth tokens (managed by application on refresh)"
  type        = "SecureString"
  value       = "{}"

  lifecycle {
    ignore_changes = [value]
  }
}

# --- S3 Bucket: DB backups ---

resource "aws_s3_bucket" "backup" {
  bucket = "fitness-db-backup-624619197129"
}

resource "aws_s3_bucket_lifecycle_configuration" "backup_lifecycle" {
  bucket = aws_s3_bucket.backup.id

  rule {
    id     = "expire-old-backups"
    status = "Enabled"

    expiration {
      days = 90
    }
  }
}
