mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

variables {
  name              = "svc-test"
  region            = "eu-north-1"
  vpc_id            = "vpc-123"
  public_subnet_ids = ["subnet-p1", "subnet-p2"]
  app_subnet_ids    = ["subnet-a1", "subnet-a2"]
  repository_url    = "111111111111.dkr.ecr.eu-north-1.amazonaws.com/svc"
  container_port    = 8000
  health_path       = "/healthz"
  retain_data       = false
}

run "ci_service" {
  command = plan
  variables {
    stage           = "ci"
    certificate_arn = ""
    access_logs     = false
    service         = { cpu = 256, memory_mib = 512, min_count = 1, max_count = 1, spot = true, log_retention_days = 7, container_insights = "disabled", image_tag = "v1" }
    alarms          = { enabled = false, email = "" }
    waf             = "off"
  }
  assert {
    condition     = aws_ecs_service.this.desired_count == 1 && one(aws_ecs_service.this.capacity_provider_strategy).capacity_provider == "FARGATE_SPOT"
    error_message = "one Spot task"
  }
  assert {
    condition     = length(aws_wafv2_web_acl.this) == 0 && length(aws_cloudwatch_metric_alarm.this) == 0 && length(aws_lb_listener.https) == 0
    error_message = "no WAF, alarms or HTTPS in ci"
  }
  assert {
    condition     = jsondecode(aws_ecs_task_definition.this.container_definitions)[0].image == "111111111111.dkr.ecr.eu-north-1.amazonaws.com/svc:v1"
    error_message = "image from the repository with the configured tag"
  }
  assert {
    condition     = jsondecode(aws_ecs_task_definition.this.container_definitions)[0].secrets == []
    error_message = "no database, no secrets"
  }
}

run "prod_service" {
  command = plan
  variables {
    stage           = "prod"
    certificate_arn = "arn:aws:acm:eu-north-1:333333333333:certificate/x"
    access_logs     = true
    retain_data     = true
    service         = { cpu = 512, memory_mib = 1024, min_count = 2, max_count = 6, spot = false, log_retention_days = 90, container_insights = "enhanced", image_tag = "v1" }
    alarms          = { enabled = true, email = "" }
    waf             = "block"
    database        = { address = "db.internal", port = 5432, db_name = "svc", secret_arn = "arn:aws:secretsmanager:eu-north-1:333333333333:secret:db", security_group_id = "sg-db" }
  }
  assert {
    condition     = length(aws_lb_listener.https) == 1 && aws_lb_listener.http.default_action[0].type == "redirect"
    error_message = "HTTPS, HTTP only redirects"
  }
  assert {
    condition     = length(aws_cloudwatch_metric_alarm.this) == 3 && length(aws_wafv2_web_acl.this) == 1
    error_message = "alarms and WAF"
  }
  assert {
    condition     = length(one(one(aws_wafv2_web_acl.this[0].rule).override_action).none) == 1
    error_message = "WAF blocks in prod"
  }
  assert {
    condition     = [for s in jsondecode(aws_ecs_task_definition.this.container_definitions)[0].secrets : s.name] == ["DB_PASSWORD"]
    error_message = "the password comes from Secrets Manager"
  }
  assert {
    condition     = !contains([for e in jsondecode(aws_ecs_task_definition.this.container_definitions)[0].environment : e.name], "DB_PASSWORD")
    error_message = "never a plain environment value"
  }
}

run "emulator_runs_no_tasks" {
  command = plan
  variables {
    stage           = "ci"
    certificate_arn = ""
    access_logs     = false
    run_tasks       = false
    service         = { cpu = 256, memory_mib = 512, min_count = 1, max_count = 1, spot = true, log_retention_days = 7, container_insights = "disabled", image_tag = "v1" }
    alarms          = { enabled = false, email = "" }
    waf             = "off"
  }
  assert {
    condition     = aws_ecs_service.this.desired_count == 0
    error_message = "no tasks on emulators"
  }
}
