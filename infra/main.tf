# Sample infrastructure for testing the Nexus DevX cost gate.
#
# This is NEVER applied. `terraform plan -refresh=false` against it produces the
# plan JSON the gate reads, and no real credentials or remote state are used.
#
# It is built to exercise every branch of the pricing catalog, so one PR proves
# the whole thing:
#
#   priced, cheap        t3.medium, a 100GB gp3 volume
#   priced, expensive    c5.4xlarge, a multi-AZ RDS instance  ← should trip a guardrail
#   priced, flat-rate    NAT gateway
#   UNPRICED on purpose  S3 + Lambda (consumption-billed; the plan has no traffic)
#   UNPRICED, unmapped   random_pet (no pricing rule at all)
#
# If the gate ever starts costing the last two groups at $0, that is a bug —
# they should appear in the PR comment WITH a stated reason.

terraform {
  required_version = ">= 1.5"
  required_providers {
    aws    = { source = "hashicorp/aws", version = "~> 5.0" }
    random = { source = "hashicorp/random", version = "~> 3.0" }
  }
}

provider "aws" {
  region = "us-east-1"

  # No real credentials needed for `plan -refresh=false` on managed resources.
  # These keep the plan runnable on a bare GitHub runner.
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
  access_key                  = "mock"
  secret_key                  = "mock"
}

# ── Priced: modest ───────────────────────────────────────────────────────────

resource "aws_instance" "api" {
  ami           = "ami-0c02fb55956c7d316"
  instance_type = "t3.medium" # ~$30/mo at list
  tags          = { Name = "nexus-demo-api" }
}

resource "aws_ebs_volume" "api_data" {
  availability_zone = "us-east-1a"
  size              = 100
  type              = "gp3" # ~$8/mo
}

# ── Priced: the change a guardrail exists to catch ───────────────────────────
#
# EDIT THIS LINE to test the gate. c5.4xlarge is ~$496/mo at list and should
# breach a $500/mo total or a $250/mo per-resource guardrail. Drop it to
# t3.small and the same PR should go green.

resource "aws_instance" "batch" {
  ami           = "ami-0c02fb55956c7d316"
  instance_type = "c5.9xlarge"
  tags          = { Name = "nexus-demo-batch" }
}

resource "aws_db_instance" "primary" {
  identifier          = "nexus-demo-primary"
  engine              = "postgres"
  instance_class      = "db.m5.xlarge"
  allocated_storage   = 100
  multi_az            = true # doubles the compute line
  username            = "nexus"
  password            = "placeholder-never-applied"
  skip_final_snapshot = true
}

# ── Priced: flat-rate infrastructure that quietly accumulates ────────────────

resource "aws_nat_gateway" "egress" {
  allocation_id = "eipalloc-0123456789abcdef0"
  subnet_id     = "subnet-0123456789abcdef0"
}

# ── Unpriced ON PURPOSE: consumption-billed ──────────────────────────────────
# A plan declares that these exist, not how hard they will be used. Costing
# them at $0 would be the most misleading thing the tool could do.

resource "aws_s3_bucket" "artifacts" {
  bucket = "nexus-demo-artifacts-placeholder"
}

resource "aws_lambda_function" "processor" {
  function_name = "nexus-demo-processor"
  role          = "arn:aws:iam::000000000000:role/placeholder"
  handler       = "index.handler"
  runtime       = "python3.11"
  filename      = "placeholder.zip"
}

# ── Unpriced: no pricing rule at all ─────────────────────────────────────────
# Stands in for the long tail of provider resources. Must be counted and named,
# never silently dropped.

resource "random_pet" "unmapped_example" {
  length = 2
}
