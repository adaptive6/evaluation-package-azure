# Adaptive6 Evaluation Package — Azure

This package deploys a set of deliberately misconfigured, non-production resources into one subscription so that Adaptive6 opens cost-saving issues on them. Adaptive6 Cloud to Code links each resource back to this repository and opens fix pull requests.

Nothing in here serves traffic. Every resource is tagged `Environment = non-production`, `Owner = adaptive6`, `Project = adaptive6-evaluation-package`.

## Prerequisites

- Terraform 1.5 or newer
- Azure CLI logged in (`az login`) to a user with **Owner** on the subscription (step 2 of the setup creates a role assignment, which Contributor cannot do).
- A Cost Management export on the subscription (the Adaptive6 Azure installer creates one). Adaptive6 uses it to calculate costs and savings.
- Resource providers registered: `Microsoft.Compute`, `Microsoft.Sql`, `Microsoft.DBforPostgreSQL`, `Microsoft.DocumentDB`, `Microsoft.Storage`, `Microsoft.Web`, `Microsoft.RecoveryServices`, `Microsoft.ContainerRegistry`, `Microsoft.Synapse`.

## Setup

1. Click **Use this template** to create your own copy of this repository in your GitHub organization, and make every edit below in your copy. Cloud to Code reads `backend.tf` from it.
2. Create the state storage account in its own resource group, so `terraform destroy`, which deletes the package's resource group, does not delete the state with it (names are global; pick one and put it in `backend.tf`):
   ```bash
   az group create -n adaptive6-evaluation-package-tfstate -l eastus
   az storage account create -n a6eval<unique> -g adaptive6-evaluation-package-tfstate -l eastus \
     --sku Standard_LRS --kind StorageV2 --allow-blob-public-access false
   az storage container create -n tfstate --account-name a6eval<unique> --auth-mode login
   # Terraform reads the state with your Azure AD login, which needs blob data access on the account:
   az role assignment create --assignee "$(az ad signed-in-user show --query id -o tsv)" \
     --role "Storage Blob Data Contributor" \
     --scope "$(az storage account show -n a6eval<unique> -g adaptive6-evaluation-package-tfstate --query id -o tsv)"
   ```
3. Replace `a6eval[SUBSCRIPTION_HASH]` in `backend.tf` with that account name.
4. Copy `terraform.tfvars.example` to `terraform.tfvars` and set `subscription_id`. If SQL Database or App Service are blocked or at zero quota in your region (common on new subscriptions), set `alt_location` to a second region such as `westus2`. If App Service plans fail with a quota error, request Basic App Service quota in the portal or set `enable_app_service = false`.
5. Apply:
   ```bash
   terraform init
   terraform apply
   ```
   Cosmos DB and Synapse take 10–15 minutes.

## Cloud to Code

1. Install the GitHub app and connect your copy of this repository.
2. In the dashboard, Settings → Cloud to Code → Add deployment: this repository, branch `main`, entry point `/`, cloud Azure. The account, container and key come from `backend.tf`.
3. After the next daily pull, the resources show **Managed by code** with a link here, and issues that carry a Terraform fix (the `azurerm_linux_virtual_machine` size) get an **Open pull request** action.

## Resources and monthly cost

Issues that depend on cost appear once the Cost Management export has its first rows, usually one to two days after `apply`.

Approximate list prices, East US, running 24/7:

| Block | USD / month |
|---|---|
| VM Standard_D2s_v3 + P4 OS disk | 75 |
| 32 GB Premium SSD at the P15 tier | 35 |
| 2 × Standard public IPs | 7 |
| VMSS 2 × D2s_v3 | 140 |
| 3 × SQL Database (S0, S1, S0) | 60 |
| PostgreSQL Flexible B1ms + geo backup | 20 |
| Cosmos DB 400 RU/s in two regions | 48 |
| Standard Load Balancer | 18 |
| 2 × App Service plan B1 (one empty, one with 2 workers) | 39 |
| Container Registry Premium | 50 |
| Storage accounts × 3, vault, Synapse (idle) | ~5 |
| **Total** | **~500 (~16.5 / day)** |

Optional, off by default: vCore SQL database GP_Gen5_2 (about +$370) and WAF_v2 Application Gateway (about +$300).

## Teardown

```bash
terraform destroy
```
The package resource group is removed with everything in it. The state account (in `adaptive6-evaluation-package-tfstate`) and the Cost Management export stay; delete them by hand if you no longer need Adaptive6 on this subscription.
