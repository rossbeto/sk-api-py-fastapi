mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

run "stage_accounts_may_pull" {
  command = plan
  variables {
    service       = "svc"
    pull_accounts = ["222222222222", "333333333333"]
  }
  assert {
    condition     = length(aws_ecr_repository_policy.pull) == 1
    error_message = "a pull policy for the stage accounts"
  }
  assert {
    condition     = aws_ecr_repository.this.image_tag_mutability == "IMMUTABLE"
    error_message = "immutable tags: a tag always means the same image"
  }
}

run "no_policy_without_other_accounts" {
  command = plan
  variables {
    service = "svc"
  }
  assert {
    condition     = length(aws_ecr_repository_policy.pull) == 0
    error_message = "single-account setups need no policy"
  }
}
