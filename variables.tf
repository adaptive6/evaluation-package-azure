variable "subscription_id" {
  description = "Subscription the evaluation resources are created in"
  type        = string
}

variable "location" {
  description = "Azure region for every resource"
  type        = string
  default     = "eastus"
}

variable "resource_group_name" {
  description = "Resource group that holds every evaluation resource"
  type        = string
  default     = "adaptive6-evaluation-package"
}

variable "alt_location" {
  description = "Region for SQL, PostgreSQL, Synapse and App Service when the primary region refuses them; defaults to location"
  type        = string
  default     = null
}

variable "secondary_location" {
  description = "Second region for the multi-region Cosmos DB account"
  type        = string
  default     = "westus"
}

variable "enable_app_service" {
  description = "Create the App Service plan; needs Basic (B1) App Service quota"
  type        = bool
  default     = true
}

variable "enable_vcore_sql_database" {
  description = "Whether to create the provisioned vCore SQL database (GP_Gen5_2). Off by default to keep the package's cost down."
  type        = bool
  default     = false
}

variable "enable_application_gateway" {
  description = "Whether to create the WAF_v2 Application Gateway. Off by default to keep the package's cost down."
  type        = bool
  default     = false
}
