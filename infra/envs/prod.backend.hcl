# Replace <STATE_BUCKET> with the bootstrap output "state_bucket"
bucket       = "<STATE_BUCKET>"
key          = "prod/terraform.tfstate"
region       = "us-east-1"
use_lockfile = true
encrypt      = true
