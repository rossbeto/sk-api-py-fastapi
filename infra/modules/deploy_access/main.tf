# The stage's deploy role for GitHub Actions (OIDC): no long-lived AWS keys anywhere. Only the repository's workflow,
# running in the GitHub Environment named like the stage, can assume it. Terraform needs direct permissions (it has
# no bootstrap roles like CDK): PowerUserAccess plus IAM limited to this service's own roles and policies.
locals {
  oidc_host = "token.actions.githubusercontent.com"
}

variable "name" {
  type        = string
  description = "<service>-<stage>"
}

variable "stage" {
  type = string
}

variable "account" {
  type = string
}

variable "github_repository" {
  type = string
}

variable "create_oidc_provider" {
  type = bool
}

resource "aws_iam_openid_connect_provider" "github" {
  count          = var.create_oidc_provider ? 1 : 0
  url            = "https://${local.oidc_host}"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = ["arn:aws:iam::${var.account}:oidc-provider/${local.oidc_host}"]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:sub"
      values   = ["repo:${var.github_repository}:environment:${var.stage}"]
    }
  }
}

resource "aws_iam_role" "deploy" {
  name               = "${var.name}-deploy"
  description        = "GitHub Actions (${var.github_repository}, environment ${var.stage}) deploys with Terraform"
  assume_role_policy = data.aws_iam_policy_document.trust.json
}

resource "aws_iam_role_policy_attachment" "power_user" {
  role       = aws_iam_role.deploy.name
  policy_arn = "arn:aws:iam::aws:policy/PowerUserAccess"
}

data "aws_iam_policy_document" "own_iam" {
  statement {
    sid = "ManageThisServicesRolesAndPolicies"
    actions = [
      "iam:AttachRolePolicy", "iam:CreatePolicy", "iam:CreatePolicyVersion", "iam:CreateRole",
      "iam:DeletePolicy", "iam:DeletePolicyVersion", "iam:DeleteRole", "iam:DeleteRolePolicy",
      "iam:DetachRolePolicy", "iam:GetPolicy", "iam:GetPolicyVersion", "iam:GetRole", "iam:GetRolePolicy",
      "iam:ListAttachedRolePolicies", "iam:ListInstanceProfilesForRole", "iam:ListPolicyVersions",
      "iam:ListRolePolicies", "iam:PassRole", "iam:PutRolePolicy", "iam:TagRole", "iam:UntagRole",
      "iam:UpdateAssumeRolePolicy",
    ]
    resources = [
      "arn:aws:iam::${var.account}:role/${var.name}-*",
      "arn:aws:iam::${var.account}:policy/${var.name}-*",
    ]
  }
}

resource "aws_iam_role_policy" "own_iam" {
  name   = "manage-own-iam"
  role   = aws_iam_role.deploy.id
  policy = data.aws_iam_policy_document.own_iam.json
}

output "role_arn" {
  value = aws_iam_role.deploy.arn
}
