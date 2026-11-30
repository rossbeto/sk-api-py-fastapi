output "address" {
  value = aws_db_instance.this.address
}

output "port" {
  value = aws_db_instance.this.port
}

output "security_group_id" {
  value = aws_security_group.db.id
}

output "secret_arn" {
  description = "Secrets Manager secret (managed by RDS) holding the master username and password"
  value       = aws_db_instance.this.master_user_secret[0].secret_arn
}
