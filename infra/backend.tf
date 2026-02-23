# ============================================================
# infra/backend.tf — Remote State Backend (S3 + DynamoDB Lock)
# ============================================================
# Before using, create the S3 bucket and DynamoDB table manually
# (or via a bootstrap Terraform config) — they cannot self-manage.
#
# aws s3api create-bucket --bucket cicd-security-pipeline-tfstate --region us-east-1
# aws s3api put-bucket-versioning --bucket cicd-security-pipeline-tfstate \
#   --versioning-configuration Status=Enabled
# aws s3api put-bucket-encryption --bucket cicd-security-pipeline-tfstate \
#   --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
# aws dynamodb create-table \
#   --table-name cicd-security-pipeline-tflock \
#   --attribute-definitions AttributeName=LockID,AttributeType=S \
#   --key-schema AttributeName=LockID,KeyType=HASH \
#   --billing-mode PAY_PER_REQUEST \
#   --region us-east-1
# ============================================================

terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket         = "cicd-security-pipeline-tfstate"
    key            = "infra/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    dynamodb_table = "cicd-security-pipeline-tflock"
  }
}
