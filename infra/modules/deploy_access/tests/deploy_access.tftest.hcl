mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

variables {
  name              = "svc-stg"
  stage             = "stg"
  account           = "222222222222"
  github_repository = "acme/svc"
}

run "role_and_provider" {
  command = plan
  variables {
    create_oidc_provider = true
  }
  assert {
    condition     = aws_iam_role.deploy.name == "svc-stg-deploy" && length(aws_iam_openid_connect_provider.github) == 1
    error_message = "one deploy role per stage, and the provider"
  }
  assert {
    condition     = one([for s in data.aws_iam_policy_document.trust.statement : [for c in s.condition : c.values[0] if c.variable == "token.actions.githubusercontent.com:sub"]])[0] == "repo:acme/svc:environment:stg"
    error_message = "only this repository's stg environment may assume it"
  }
}

run "existing_provider" {
  command = plan
  variables {
    create_oidc_provider = false
  }
  assert {
    condition     = length(aws_iam_openid_connect_provider.github) == 0
    error_message = "no second provider in an account that has one"
  }
}
