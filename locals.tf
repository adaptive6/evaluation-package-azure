locals {
  alt_location = coalesce(var.alt_location, var.location)
  prefix       = "adaptive6-playbook"
  tags = {
    Environment = "non-production"
    Owner       = "adaptive6"
    Project     = "adaptive6-evaluation-package"
  }
}
