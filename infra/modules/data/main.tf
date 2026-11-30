# RDS Postgres for the stage. The master password is managed by RDS in Secrets Manager
# (manage_master_user_password): it never appears in Terraform state or in any file.
resource "aws_db_subnet_group" "this" {
  name       = "${var.name}-db"
  subnet_ids = var.subnet_ids
}

resource "aws_security_group" "db" {
  name        = "${var.name}-db"
  description = "Postgres: only the service may connect"
  vpc_id      = var.vpc_id
}

resource "aws_db_instance" "this" {
  identifier                          = "${var.name}-db"
  engine                              = "postgres"
  engine_version                      = "17"
  instance_class                      = "db.${var.database.instance_class}" # config holds the class without db.
  allocated_storage                   = var.database.allocated_storage_gib
  storage_encrypted                   = true
  db_name                             = var.db_name
  username                            = "appadmin"
  manage_master_user_password         = true
  db_subnet_group_name                = aws_db_subnet_group.this.name
  vpc_security_group_ids              = [aws_security_group.db.id]
  multi_az                            = var.database.multi_az
  backup_retention_period             = var.database.backup_retention_days
  deletion_protection                 = var.database.deletion_protection
  performance_insights_enabled        = var.database.performance_insights
  iam_database_authentication_enabled = true
  auto_minor_version_upgrade          = true
  publicly_accessible                 = false
  copy_tags_to_snapshot               = true
  skip_final_snapshot                 = !var.retain_data
  final_snapshot_identifier           = var.retain_data ? "${var.name}-db-final" : null
}
