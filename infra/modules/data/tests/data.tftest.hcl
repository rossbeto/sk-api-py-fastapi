mock_provider "aws" {}

variables {
  name       = "svc-prod"
  db_name    = "svc"
  vpc_id     = "vpc-123"
  subnet_ids = ["subnet-1", "subnet-2", "subnet-3"]
}

run "prod_database" {
  command = plan
  variables {
    retain_data = true
    database = {
      instance_class        = "m7g.large"
      multi_az              = true
      allocated_storage_gib = 20
      backup_retention_days = 30
      deletion_protection   = true
      performance_insights  = true
    }
  }
  assert {
    condition = (
      aws_db_instance.this.multi_az && aws_db_instance.this.deletion_protection &&
      aws_db_instance.this.storage_encrypted && aws_db_instance.this.backup_retention_period == 30
    )
    error_message = "prod protection"
  }
  assert {
    condition     = aws_db_instance.this.manage_master_user_password && aws_db_instance.this.password == null
    error_message = "RDS manages the password: it is never in state or files"
  }
  assert {
    condition     = aws_db_instance.this.instance_class == "db.m7g.large" && !aws_db_instance.this.skip_final_snapshot
    error_message = "class prefix and final snapshot"
  }
  assert {
    condition     = aws_db_instance.this.username == "appadmin" && !aws_db_instance.this.publicly_accessible
    error_message = "letters-only master user, private"
  }
}

run "disposable_database" {
  command = plan
  variables {
    retain_data = false
    database = {
      instance_class        = "t4g.micro"
      multi_az              = false
      allocated_storage_gib = 20
      backup_retention_days = 1
      deletion_protection   = false
      performance_insights  = false
    }
  }
  assert {
    condition     = aws_db_instance.this.skip_final_snapshot && aws_db_instance.this.final_snapshot_identifier == null
    error_message = "ci data is disposable"
  }
}
