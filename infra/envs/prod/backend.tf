# State per stage (D-45): its own key, locked with S3's native lockfile. Create the bucket once per account.
terraform {
  backend "s3" {
    bucket       = "sk-api-py-fastapi-tfstate-333333333333" # the stage's account (config/prod.yaml)
    key          = "prod/terraform.tfstate"
    region       = "eu-north-1"
    encrypt      = true
    use_lockfile = true
  }
}
