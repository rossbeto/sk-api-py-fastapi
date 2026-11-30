# Every stage file plans, and the prod rules refuse an unsafe prod (terraform test, plan only, no credentials).
mock_provider "aws" {
  # IAM policy documents must be valid JSON even when mocked.
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

variables {
  service_name   = "sk-api-py-fastapi"
  container_port = 8000
  health_path    = "/healthz"
  repository_url = "111111111111.dkr.ecr.eu-north-1.amazonaws.com/sk-api-py-fastapi"
}

run "ci_plans" {
  command = plan
  variables {
    config = yamldecode(file("../../config/ci.yaml"))
  }
}

run "stg_plans" {
  command = plan
  variables {
    config = yamldecode(file("../../config/stg.yaml"))
  }
}

run "prod_plans" {
  command = plan
  variables {
    config = yamldecode(file("../../config/prod.yaml"))
  }
}

run "prod_needs_three_azs" {
  command = plan
  variables {
    config = merge(yamldecode(file("../../config/prod.yaml")), {
      network = { cidr = "10.30.0.0/16", az_count = 2, nat_gateways = 2, flow_logs = true }
    })
  }
  expect_failures = [var.config]
}

run "prod_needs_waf_block" {
  command = plan
  variables {
    config = merge(yamldecode(file("../../config/prod.yaml")), { waf = "count" })
  }
  expect_failures = [var.config]
}

run "prod_needs_a_certificate" {
  command = plan
  variables {
    config = merge(yamldecode(file("../../config/prod.yaml")), { certificate_arn = "" })
  }
  expect_failures = [var.config]
}

run "prod_needs_on_demand_capacity" {
  command = plan
  variables {
    config = merge(yamldecode(file("../../config/prod.yaml")), {
      service = merge(yamldecode(file("../../config/prod.yaml")).service, { spot = true })
    })
  }
  expect_failures = [var.config]
}

run "prod_database_is_protected" {
  command = plan
  variables {
    config = merge(yamldecode(file("../../config/prod.yaml")), {
      database = merge(yamldecode(file("../../config/prod.yaml")).database, { multi_az = false })
    })
  }
  expect_failures = [var.config]
}

run "min_count_cannot_exceed_max_count" {
  command = plan
  variables {
    config = merge(yamldecode(file("../../config/ci.yaml")), {
      service = merge(yamldecode(file("../../config/ci.yaml")).service, { min_count = 5 })
    })
  }
  expect_failures = [var.config]
}
