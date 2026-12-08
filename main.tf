# Every resource below is a non-production example with a cost-saving issue that Adaptive6 opens once
# the subscription's cost export has a day or two of data. All resources are tagged non-production.
#
# SQL, PostgreSQL, Synapse and App Service go to local.alt_location: new subscriptions often have those
# services blocked or at zero quota in their primary region.

resource "azurerm_resource_group" "main" {
  name     = var.resource_group_name
  location = var.location
  tags     = local.tags
}

# ---------------------------------------------------------------------------------------------------
# Network (shared)
# ---------------------------------------------------------------------------------------------------

resource "azurerm_virtual_network" "main" {
  name                = "${local.prefix}-vnet-001"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  address_space       = ["10.0.0.0/16"]
  tags                = local.tags
}

resource "azurerm_subnet" "compute" {
  name                 = "${local.prefix}-subnet-001"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.0.1.0/24"]
}

resource "azurerm_network_security_group" "compute" {
  name                = "${local.prefix}-nsg-001"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags
}

resource "azurerm_subnet_network_security_group_association" "compute" {
  subnet_id                 = azurerm_subnet.compute.id
  network_security_group_id = azurerm_network_security_group.compute.id
}

# ---------------------------------------------------------------------------------------------------
# Compute
# ---------------------------------------------------------------------------------------------------

# Older VM size (v3), on demand, with a managed OS disk: Adaptive6 opens issues to move it to a newer, Arm
# or Spot size, and to downsize it once utilization data arrives.
resource "azurerm_network_interface" "vm" {
  name                = "${local.prefix}-vm-001-nic"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.compute.id
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_linux_virtual_machine" "example" {
  name                            = "${local.prefix}-vm-001"
  location                        = azurerm_resource_group.main.location
  resource_group_name             = azurerm_resource_group.main.name
  size                            = "Standard_D2s_v3"
  admin_username                  = "adaptive6"
  disable_password_authentication = true
  network_interface_ids           = [azurerm_network_interface.vm.id]
  tags                            = local.tags

  admin_ssh_key {
    username   = "adaptive6"
    public_key = tls_private_key.vm.public_key_openssh
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Premium_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }
}

# Premium SSD set to a higher performance tier than it uses: Adaptive6 opens an issue to lower the tier.
resource "azurerm_managed_disk" "premium_tier" {
  name                 = "${local.prefix}-disk-p15"
  location             = azurerm_resource_group.main.location
  resource_group_name  = azurerm_resource_group.main.name
  storage_account_type = "Premium_LRS"
  create_option        = "Empty"
  disk_size_gb         = 32
  tier                 = "P15"
  tags                 = local.tags
}

resource "azurerm_virtual_machine_data_disk_attachment" "premium_tier" {
  managed_disk_id    = azurerm_managed_disk.premium_tier.id
  virtual_machine_id = azurerm_linux_virtual_machine.example.id
  lun                = 0
  caching            = "ReadOnly"
}

# The generated SSH key (like the random admin passwords below) is kept in the Terraform state and
# does not expire. The VM has no public IP; keep the state storage account private.
resource "tls_private_key" "vm" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

# Static public IP attached to nothing: Adaptive6 opens an issue to delete it.
resource "azurerm_public_ip" "unattached" {
  name                = "${local.prefix}-pip-unattached"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.tags
}

# Scale set with a fixed instance count and no autoscale setting: Adaptive6 opens an issue to add
# autoscaling. Dsv3 is the family a new subscription has quota for.
resource "azurerm_linux_virtual_machine_scale_set" "fixed" {
  name                            = "${local.prefix}-vmss-001"
  location                        = azurerm_resource_group.main.location
  resource_group_name             = azurerm_resource_group.main.name
  sku                             = "Standard_D2s_v3"
  instances                       = 2
  admin_username                  = "adaptive6"
  disable_password_authentication = true
  upgrade_mode                    = "Manual"
  tags                            = local.tags

  admin_ssh_key {
    username   = "adaptive6"
    public_key = tls_private_key.vm.public_key_openssh
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts-gen2"
    version   = "latest"
  }

  os_disk {
    storage_account_type = "Standard_LRS"
    caching              = "ReadWrite"
  }

  network_interface {
    name    = "primary"
    primary = true

    ip_configuration {
      name      = "internal"
      primary   = true
      subnet_id = azurerm_subnet.compute.id
    }
  }
}

# ---------------------------------------------------------------------------------------------------
# Databases
# ---------------------------------------------------------------------------------------------------

resource "random_password" "db" {
  length  = 24
  special = false
  # Azure SQL and Synapse need 3 of the 4 character types.
  min_upper   = 1
  min_lower   = 1
  min_numeric = 1
}

# Three Standard-tier databases on one server, outside an elastic pool: Adaptive6 opens issues to move them
# into a pool, and to downsize the S1 once utilization data arrives.
resource "azurerm_mssql_server" "example" {
  name                         = "${local.prefix}-sqlsrv-${random_string.suffix.result}"
  location                     = local.alt_location
  resource_group_name          = azurerm_resource_group.main.name
  version                      = "12.0"
  administrator_login          = "adaptiveTest"
  administrator_login_password = random_password.db.result
  minimum_tls_version          = "1.2"
  tags                         = local.tags
}

resource "azurerm_mssql_database" "dtu_001" {
  name      = "${local.prefix}-sqldb-001"
  server_id = azurerm_mssql_server.example.id
  sku_name  = "S0"
  tags      = local.tags
}

resource "azurerm_mssql_database" "dtu_002" {
  name      = "${local.prefix}-sqldb-002"
  server_id = azurerm_mssql_server.example.id
  sku_name  = "S1"
  tags      = local.tags
}

resource "azurerm_mssql_database" "dtu_003" {
  name      = "${local.prefix}-sqldb-003"
  server_id = azurerm_mssql_server.example.id
  sku_name  = "S0"
  tags      = local.tags
}

# vCore database paying for the SQL license: Adaptive6 opens an issue to use Azure Hybrid Benefit. The
# smallest size costs about $370/month, so it is off by default.
resource "azurerm_mssql_database" "vcore" {
  count        = var.enable_vcore_sql_database ? 1 : 0
  name         = "${local.prefix}-sqldb-vcore"
  server_id    = azurerm_mssql_server.example.id
  sku_name     = "GP_Gen5_2"
  license_type = "LicenseIncluded"
  max_size_gb  = 32
  tags         = local.tags
}

# PostgreSQL with geo-redundant backups kept for 35 days in non-production: Adaptive6 opens an issue on the
# backup settings.
resource "azurerm_postgresql_flexible_server" "example" {
  name                          = "${local.prefix}-pg-${random_string.suffix.result}"
  location                      = local.alt_location
  resource_group_name           = azurerm_resource_group.main.name
  version                       = "16"
  administrator_login           = "adaptiveTest"
  administrator_password        = random_password.db.result
  sku_name                      = "B_Standard_B1ms"
  storage_mb                    = 32768
  backup_retention_days         = 35
  geo_redundant_backup_enabled  = true
  public_network_access_enabled = false
  tags                          = local.tags

  lifecycle {
    # Azure picks the zone; without this a later plan tries to move the server.
    ignore_changes = [zone]
  }
}

# Cosmos DB account replicated to a second region in non-production: Adaptive6 opens an issue to use one
# region.
resource "azurerm_cosmosdb_account" "example" {
  name                = "${local.prefix}-cosmos-${random_string.suffix.result}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  offer_type          = "Standard"
  kind                = "GlobalDocumentDB"
  tags                = local.tags

  public_network_access_enabled = false

  consistency_policy {
    consistency_level = "Session"
  }

  geo_location {
    location          = azurerm_resource_group.main.location
    failover_priority = 0
  }

  geo_location {
    location          = var.secondary_location
    failover_priority = 1
  }
}

resource "azurerm_cosmosdb_sql_database" "example" {
  name                = "playbook"
  resource_group_name = azurerm_resource_group.main.name
  account_name        = azurerm_cosmosdb_account.example.name
  throughput          = 400
}

# ---------------------------------------------------------------------------------------------------
# Storage
# ---------------------------------------------------------------------------------------------------

resource "random_string" "suffix" {
  length  = 6
  lower   = true
  upper   = false
  numeric = true
  special = false
}

# Geo-redundant storage with no lifecycle policy in non-production: Adaptive6 opens issues to use cheaper
# replication and add a lifecycle policy.
resource "azurerm_storage_account" "ragrs" {
  name                            = "a6playbook${random_string.suffix.result}"
  location                        = azurerm_resource_group.main.location
  resource_group_name             = azurerm_resource_group.main.name
  account_tier                    = "Standard"
  account_replication_type        = "RAGRS"
  account_kind                    = "StorageV2"
  allow_nested_items_to_be_public = false
  tags                            = local.tags
}

# Premium storage in non-production: Adaptive6 opens an issue to use a cheaper performance tier.
resource "azurerm_storage_account" "premium" {
  name                            = "a6playbookprem${random_string.suffix.result}"
  location                        = azurerm_resource_group.main.location
  resource_group_name             = azurerm_resource_group.main.name
  account_tier                    = "Premium"
  account_kind                    = "BlockBlobStorage"
  account_replication_type        = "LRS"
  allow_nested_items_to_be_public = false
  tags                            = local.tags
}

# ---------------------------------------------------------------------------------------------------
# Networking services
# ---------------------------------------------------------------------------------------------------

# WAF_v2 Application Gateway with nothing behind it in non-production: Adaptive6 opens an issue to use a
# cheaper load balancer. About $300/month, so it is off by default.
resource "azurerm_subnet" "appgw" {
  count                = var.enable_application_gateway ? 1 : 0
  name                 = "${local.prefix}-subnet-appgw"
  resource_group_name  = azurerm_resource_group.main.name
  virtual_network_name = azurerm_virtual_network.main.name
  address_prefixes     = ["10.0.2.0/24"]
}

resource "azurerm_public_ip" "appgw" {
  count               = var.enable_application_gateway ? 1 : 0
  name                = "${local.prefix}-appgw-pip"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.tags
}

# Azure no longer creates WAF_v2 gateways with inline WAF settings, so the rules live in a policy.
resource "azurerm_web_application_firewall_policy" "waf" {
  count               = var.enable_application_gateway ? 1 : 0
  name                = "${local.prefix}-waf-policy"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags

  policy_settings {
    enabled = true
    mode    = "Detection"
  }

  managed_rules {
    managed_rule_set {
      type    = "OWASP"
      version = "3.2"
    }
  }
}

resource "azurerm_application_gateway" "waf" {
  count               = var.enable_application_gateway ? 1 : 0
  name                = "${local.prefix}-appgw"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.tags

  sku {
    name     = "WAF_v2"
    tier     = "WAF_v2"
    capacity = 1
  }

  firewall_policy_id = azurerm_web_application_firewall_policy.waf[0].id

  gateway_ip_configuration {
    name      = "gateway"
    subnet_id = azurerm_subnet.appgw[0].id
  }

  frontend_port {
    name = "http"
    port = 80
  }

  frontend_ip_configuration {
    name                 = "public"
    public_ip_address_id = azurerm_public_ip.appgw[0].id
  }

  backend_address_pool {
    name = "empty"
  }

  backend_http_settings {
    name                  = "http"
    cookie_based_affinity = "Disabled"
    port                  = 80
    protocol              = "Http"
    request_timeout       = 30
  }

  http_listener {
    name                           = "http"
    frontend_ip_configuration_name = "public"
    frontend_port_name             = "http"
    protocol                       = "Http"
  }

  request_routing_rule {
    name                       = "http"
    priority                   = 100
    rule_type                  = "Basic"
    http_listener_name         = "http"
    backend_address_pool_name  = "empty"
    backend_http_settings_name = "http"
  }
}

# Standard load balancer with no backend members: Adaptive6 opens an issue to delete it.
resource "azurerm_public_ip" "lb" {
  name                = "${local.prefix}-lb-pip"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = local.tags
}

resource "azurerm_lb" "example" {
  name                = "${local.prefix}-lb"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "Standard"
  tags                = local.tags

  frontend_ip_configuration {
    name                 = "public"
    public_ip_address_id = azurerm_public_ip.lb.id
  }
}

resource "azurerm_lb_backend_address_pool" "example" {
  name            = "backend"
  loadbalancer_id = azurerm_lb.example.id
}

resource "azurerm_lb_rule" "http" {
  name                           = "http"
  loadbalancer_id                = azurerm_lb.example.id
  protocol                       = "Tcp"
  frontend_port                  = 80
  backend_port                   = 80
  frontend_ip_configuration_name = "public"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.example.id]
}

# ---------------------------------------------------------------------------------------------------
# App Service and Functions
# ---------------------------------------------------------------------------------------------------

# App Service plan with no apps: Adaptive6 opens an issue to delete it. App Service needs quota that new
# subscriptions often have at zero; set enable_app_service = false until it is granted.
resource "azurerm_service_plan" "empty" {
  count               = var.enable_app_service ? 1 : 0
  name                = "${local.prefix}-asp-empty"
  location            = local.alt_location
  resource_group_name = azurerm_resource_group.main.name
  os_type             = "Linux"
  sku_name            = "B1"
  tags                = local.tags
}

# Two workers serving one idle web app: Adaptive6 opens an issue to scale the plan down. Needs the same
# App Service quota as the plan above.
resource "azurerm_service_plan" "overprovisioned" {
  count               = var.enable_app_service ? 1 : 0
  name                = "${local.prefix}-asp-overprov"
  location            = local.alt_location
  resource_group_name = azurerm_resource_group.main.name
  os_type             = "Linux"
  sku_name            = "B1"
  worker_count        = 2
  tags                = local.tags
}

resource "azurerm_linux_web_app" "idle" {
  count               = var.enable_app_service ? 1 : 0
  name                = "${local.prefix}-app-${random_string.suffix.result}"
  location            = local.alt_location
  resource_group_name = azurerm_resource_group.main.name
  service_plan_id     = azurerm_service_plan.overprovisioned[0].id
  tags                = local.tags

  site_config {
    always_on = false
    application_stack {
      node_version = "20-lts"
    }
  }
}

# ---------------------------------------------------------------------------------------------------
# Logs, backup, registry
# ---------------------------------------------------------------------------------------------------

# Recovery Services vault with nothing protected: Adaptive6 opens an issue to delete it.
resource "azurerm_recovery_services_vault" "example" {
  name                = "${local.prefix}-rsv"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "Standard"
  tags                = local.tags
}

# Premium registry with nothing in it in non-production: Adaptive6 opens an issue to use a cheaper tier.
resource "azurerm_container_registry" "example" {
  name                = "a6playbookacr${random_string.suffix.result}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  sku                 = "Premium"
  admin_enabled       = false
  tags                = local.tags
}

# ---------------------------------------------------------------------------------------------------
# Analytics
# ---------------------------------------------------------------------------------------------------

# Synapse Spark pool with auto-pause and cache off: Adaptive6 opens issues to turn them on. Billed only while
# a Spark session runs, so idle it costs nothing beyond the Data Lake account.
resource "azurerm_storage_account" "synapse" {
  name                            = "a6playbookdl${random_string.suffix.result}"
  location                        = azurerm_resource_group.main.location
  resource_group_name             = azurerm_resource_group.main.name
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  account_kind                    = "StorageV2"
  is_hns_enabled                  = true
  allow_nested_items_to_be_public = false
  tags                            = local.tags
}

resource "azurerm_storage_data_lake_gen2_filesystem" "synapse" {
  name               = "synapse"
  storage_account_id = azurerm_storage_account.synapse.id
}

resource "azurerm_synapse_workspace" "example" {
  name                                 = "${local.prefix}-synapse-${random_string.suffix.result}"
  location                             = local.alt_location
  resource_group_name                  = azurerm_resource_group.main.name
  storage_data_lake_gen2_filesystem_id = azurerm_storage_data_lake_gen2_filesystem.synapse.id
  sql_administrator_login              = "adaptiveTest"
  sql_administrator_login_password     = random_password.db.result
  tags                                 = local.tags

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_synapse_spark_pool" "example" {
  name                 = "playbook"
  synapse_workspace_id = azurerm_synapse_workspace.example.id
  node_size_family     = "MemoryOptimized"
  node_size            = "Small"
  node_count           = 3
  spark_version        = "3.4"
  cache_size           = 0
  tags                 = local.tags
  # No auto_pause block: the pool never pauses on its own.
}
