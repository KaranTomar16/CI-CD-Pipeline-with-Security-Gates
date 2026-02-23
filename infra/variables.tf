# ============================================================
# infra/variables.tf — Input Variables
# ============================================================

variable "aws_region" {
  description = "AWS region to deploy resources into"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Name used to prefix all resources"
  type        = string
  default     = "cicd-security-pipeline"
}

variable "environment" {
  description = "Deployment environment: dev | staging | production"
  type        = string
  default     = "production"

  validation {
    condition     = contains(["dev", "staging", "production"], var.environment)
    error_message = "Environment must be one of: dev, staging, production"
  }
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.micro"
}

variable "ami_id" {
  description = "Amazon Machine Image ID (Ubuntu 22.04 LTS in us-east-1)"
  type        = string
  default     = "ami-0c7217cdde317cfec"  # Ubuntu 22.04 LTS us-east-1
}

variable "allowed_cidr_blocks" {
  description = "CIDR blocks allowed to reach the application on port 5000"
  type        = list(string)
  default     = ["0.0.0.0/0"]  # Restrict to your IP in production
}

variable "ssh_allowed_cidr" {
  description = "CIDR allowed to SSH to EC2 (restrict to your IP!)"
  type        = string
  default     = "0.0.0.0/0"  # CHANGE THIS to your IP/32
}

variable "key_pair_name" {
  description = "EC2 key pair name for SSH access"
  type        = string
  default     = "cicd-deploy-key"
}

variable "ecr_image_tag_mutability" {
  description = "ECR image tag mutability: MUTABLE | IMMUTABLE"
  type        = string
  default     = "IMMUTABLE"
}
