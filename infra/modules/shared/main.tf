# Resources shared by all stages: the image repository (one image, promoted ci -> stg -> prod by digest).
variable "service" {
  type = string
}

variable "pull_accounts" {
  type        = list(string)
  default     = []
  description = "Accounts (stg, prod) allowed to pull images from this repository"
}

resource "aws_ecr_repository" "this" {
  name                 = var.service
  image_tag_mutability = "IMMUTABLE"
  image_scanning_configuration {
    scan_on_push = true
  }
  encryption_configuration {
    encryption_type = "AES256"
  }
}

resource "aws_ecr_lifecycle_policy" "this" {
  repository = aws_ecr_repository.this.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "keep the last 50 images"
      selection    = { tagStatus = "any", countType = "imageCountMoreThan", countNumber = 50 }
      action       = { type = "expire" }
    }]
  })
}

data "aws_iam_policy_document" "pull" {
  count = length(var.pull_accounts) > 0 ? 1 : 0
  statement {
    sid     = "PullFromStageAccounts"
    actions = ["ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
    principals {
      type        = "AWS"
      identifiers = [for a in var.pull_accounts : "arn:aws:iam::${a}:root"]
    }
  }
}

resource "aws_ecr_repository_policy" "pull" {
  count      = length(var.pull_accounts) > 0 ? 1 : 0
  repository = aws_ecr_repository.this.name
  policy     = data.aws_iam_policy_document.pull[0].json
}

output "repository_url" {
  value = aws_ecr_repository.this.repository_url
}
