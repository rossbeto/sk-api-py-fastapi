mock_provider "aws" {
  # IAM policy documents must be valid JSON even when mocked.
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
}

variables {
  name   = "svc-test"
  region = "eu-north-1"
  cidr   = "10.0.0.0/16"
}

run "three_azs_with_a_nat_gateway_each_and_flow_logs" {
  command = plan
  variables {
    az_count     = 3
    nat_gateways = 3
    flow_logs    = true
  }
  assert {
    condition     = length(aws_subnet.app) == 3 && length(aws_subnet.data) == 3 && length(aws_subnet.public) == 3
    error_message = "one subnet of each tier per AZ"
  }
  assert {
    condition     = [for s in aws_subnet.app : s.availability_zone] == ["eu-north-1a", "eu-north-1b", "eu-north-1c"]
    error_message = "explicit AZs in order"
  }
  assert {
    condition     = length(aws_nat_gateway.this) == 3 && length(aws_flow_log.this) == 1
    error_message = "NAT per AZ and flow logs"
  }
}

run "two_azs_one_nat_no_flow_logs" {
  command = plan
  variables {
    az_count     = 2
    nat_gateways = 1
    flow_logs    = false
  }
  assert {
    condition     = length(aws_nat_gateway.this) == 1 && length(aws_flow_log.this) == 0
    error_message = "ci shape"
  }
  assert {
    condition     = alltrue([for s in aws_subnet.public : s.map_public_ip_on_launch == false])
    error_message = "no public IPs by default"
  }
}

run "az_count_is_validated" {
  command = plan
  variables {
    az_count     = 4
    nat_gateways = 1
    flow_logs    = false
  }
  expect_failures = [var.az_count]
}
