terraform {
  required_version = ">= 1.5"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }

  # State lives in a storage account inside the evaluated subscription.
  backend "azurerm" {
    resource_group_name  = "adaptive6-evaluation-package-tfstate" # Not the package resource group: destroy deletes that one
    storage_account_name = "a6eval[SUBSCRIPTION_HASH]"            # Replace with the account created in step 2 of the README
    container_name       = "tfstate"
    key                  = "terraform.tfstate"
    use_azuread_auth     = true
  }
}
