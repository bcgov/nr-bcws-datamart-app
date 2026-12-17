

module "backend_plan" {
  source  = "Azure/avm-res-web-serverfarm/azurerm"
  version = "2.0.8"

  name                   = "${var.app_name}-backend-asp"
  parent_id              = var.resource_group_id
  location               = var.location
  os_type                = "Linux"
  sku_name               = var.app_service_sku_name_backend
  worker_count           = var.app_service_plan_worker_count
  zone_balancing_enabled = false
  tags                   = var.common_tags

  enable_telemetry = var.enable_telemetry
}

module "download_api_plan" {
  source  = "Azure/avm-res-web-serverfarm/azurerm"
  version = "2.0.8"

  name                   = "${var.app_name}-download-api-asp"
  parent_id              = var.resource_group_id
  location               = var.location
  os_type                = "Linux"
  sku_name               = var.app_service_sku_name_download_api
  worker_count           = var.app_service_plan_download_api_worker_count
  zone_balancing_enabled = false
  tags                   = var.common_tags

  enable_telemetry = var.enable_telemetry
}


module "backend_site" {
  source  = "Azure/avm-res-web-site/azurerm"
  version = "0.24.1"

  kind                     = "webapp"
  name                     = "${var.repo_name}-${var.app_env}-api"
  parent_id                = var.resource_group_id
  location                 = var.location
  os_type                  = "Linux"
  service_plan_resource_id = module.backend_plan.resource_id

  https_only                = true
  virtual_network_subnet_id = var.backend_subnet_id

  managed_identities = {
    system_assigned            = true
    user_assigned_resource_ids = var.user_assigned_identity_id != "" ? [var.user_assigned_identity_id] : []
  }

  # Enabled so that the access restrictions below decide who can call the API. When this is disabled,
  # Azure rejects all public traffic and ignores the IP rules.
  public_network_access_enabled = true

  site_config = {
    always_on                               = true
    container_registry_use_managed_identity = local.api_registry_is_acr
    minimum_tls_version                     = "1.3"
    health_check_path                       = "/"
    ftps_state                              = "Disabled"

    ip_restriction_default_action = "Deny"
    ip_restriction                = local.backend_ip_restrictions

    application_stack = {
      docker = {
        docker_registry_url = "https://${local.api_registry_host}"
        docker_image_name   = local.api_repository
        docker_image_tag    = local.api_image_tag
      }
    }

    cors = {
      allowed_origins     = ["*"]
      support_credentials = false
    }
  }

  app_settings = {
    # Data API builder listens on port 5000 inside the container.
    WEBSITES_PORT                  = "5000"
    FABRIC_SQL_CONNECTION_STRING   = var.fabric_sql_connection_string
    FABRIC_SQL_CONNECTION_STRING_2 = var.fabric_sql_connection_string_2
    DAB_RUNTIME_MODE               = var.dab_runtime_mode
    DAB_CORS_ORIGIN                = "*"
    DOCKER_ENABLE_CI               = "true"
    # Health check eviction time in minutes; the AVM module has no site_config equivalent.
    WEBSITE_HEALTHCHECK_MAXPINGFAILURES   = "2"
    APPLICATIONINSIGHTS_CONNECTION_STRING = var.appinsights_connection_string
    APPINSIGHTS_INSTRUMENTATIONKEY        = var.appinsights_instrumentation_key
    WEBSITE_SKIP_RUNNING_KUDUAGENT        = "false"
    WEBSITES_ENABLE_APP_SERVICE_STORAGE   = "false"
    WEBSITE_ENABLE_SYNC_UPDATE_SITE       = "1"
  }

  logs = {
    default = {
      detailed_error_messages = true
      failed_requests_tracing = true
      application_logs = {
        default = {
          file_system = {
            # "Off" hides container stdout and stderr from the portal Log stream, which is where Data API builder writes its logs.
            level = var.log_level
          }
        }
      }
      http_logs = {
        default = {
          file_system = {
            retention_in_days = 7
            retention_in_mb   = 100
          }
        }
      }
    }
  }

  # avm-res-web-site no longer creates Application Insights internally (as of v0.22) —
  # it only wires up an externally managed instance via application_insights_connection_string
  # / application_insights_key, which we don't pass since the monitoring module already
  # provisions App Insights and its LAW; connection string & key are passed via app_settings above.
  tags             = var.common_tags
  enable_telemetry = var.enable_telemetry
}

module "download_api_site" {
  source  = "Azure/avm-res-web-site/azurerm"
  version = "0.23.0"

  kind                     = "webapp"
  name                     = "${var.repo_name}-${var.app_env}-download-api"
  parent_id                = var.resource_group_id
  location                 = var.location
  os_type                  = "Linux"

  service_plan_resource_id = module.backend_plan.resource_id

  https_only                = true
  virtual_network_subnet_id = var.backend_subnet_id

  managed_identities = {
    system_assigned            = true
    user_assigned_resource_ids = [
      var.download_queue_identity_id,
      var.download_blob_identity_id
    ]
  }

  # Enabled so that the access restrictions below decide who can call the API. When this is disabled,
  # Azure rejects all public traffic and ignores the IP rules.
  public_network_access_enabled = true

  site_config = {
    always_on                               = true
    container_registry_use_managed_identity = local.download_api_registry_is_acr
    minimum_tls_version                     = "1.3"
    health_check_path                       = "/actuator/health"
    ftps_state                              = "Disabled"

    ip_restriction_default_action = "Deny"
    ip_restriction                = local.backend_ip_restrictions

    application_stack = {
      docker = {
        docker_registry_url = "https://${local.download_api_registry_host}"
        docker_image_name   = local.download_api_repository
        docker_image_tag    = local.download_api_image_tag
      }
    }
  }

  app_settings = {
    WEBSITES_PORT = "8080"

    DATAMART_GRAPHQL_URL = "https://${module.backend_site.resource_uri}/graphql"
    DATAMART_TIMEOUT_SECONDS = tostring(var.datamart_timeout_seconds)
    DOWNLOAD_LINK_HOST = var.enable_frontdoor ? var.download_vanity_host : ""
    DOWNLOAD_SYNC_THRESHOLD  = tostring(var.download_sync_threshold)
    DOWNLOAD_PAGE_SIZE       = tostring(var.download_page_size)
    BC_NOTIFY_API_KEY        = var.bc_notify_api_key
    BC_NOTIFY_EMAIL_ENDPOINT = var.bc_notify_email_endpoint
    BC_NOTIFY_DOWNLOAD_SUCCESS_TEMPLATE_ID = var.bc_notify_download_success_template_id
    BC_NOTIFY_DOWNLOAD_FAILURE_TEMPLATE_ID = var.bc_notify_download_failure_template_id
    BC_NOTIFY_ADMIN_EMAIL   = var.bc_notify_admin_email


    APPLICATIONINSIGHTS_CONNECTION_STRING = var.appinsights_connection_string
    APPINSIGHTS_INSTRUMENTATIONKEY        = var.appinsights_instrumentation_key

    WEBSITES_ENABLE_APP_SERVICE_STORAGE = "false"
    WEBSITE_ENABLE_SYNC_UPDATE_SITE     = "1"
    WEBSITES_CONTAINER_START_TIME_LIMIT = "180"

    DOWNLOAD_QUEUE_NAME          = var.download_queue_name
    DOWNLOAD_STORAGE_ACCOUNT_NAME = var.storage_account_name
    DOWNLOAD_QUEUE_CLIENT_ID = var.download_queue_identity_client_id
    DOWNLOAD_BLOB_CLIENT_ID = var.download_blob_identity_client_id
    DOWNLOAD_BLOB_CONTAINER_NAME = var.download_blob_container_name
    DOWNLOAD_BLOB_HOST = var.download_blob_host

    DOWNLOAD_SCHEDULER_ENABLED = tostring(var.download_scheduler_enabled)
    DOWNLOAD_SCHEDULER_CRON = var.download_scheduler_cron
    DOWNLOAD_QUEUE_VISIBILITY_TIMEOUT_SECONDS = tostring(var.download_queue_visibility_timeout_seconds)
    DOWNLOAD_QUEUE_RETRY_COUNT = tostring(var.download_queue_retry_count)
    DOWNLOAD_QUEUE_RETRY_BACKOFF_MINUTES = tostring(var.download_queue_retry_backoff_minutes)

  }

  logs = {
    default = {
      detailed_error_messages = true
      failed_requests_tracing = true

      application_logs = {
        default = {
          file_system = {
            level = var.log_level
          }
        }
      }

      http_logs = {
        default = {
          file_system = {
            retention_in_days = 7
            retention_in_mb   = 100
          }
        }
      }
    }
  }

  tags             = var.common_tags
  enable_telemetry = var.enable_telemetry
}

resource "azurerm_cdn_frontdoor_origin_group" "backend_origin_group" {
  count                    = var.enable_frontdoor ? 1 : 0
  name                     = "${var.repo_name}-${var.app_env}-backend-origin-group"
  cdn_frontdoor_profile_id = var.backend_frontdoor_id
  session_affinity_enabled = false

  load_balancing {
    sample_size                 = 4
    successful_samples_required = 3
  }

}

resource "azurerm_cdn_frontdoor_origin_group" "backend_download_origin_group" {
  count                    = var.enable_frontdoor ? 1 : 0
  name                     = "${var.repo_name}-${var.app_env}-backend-download-origin-group"
  cdn_frontdoor_profile_id = var.backend_frontdoor_id
  session_affinity_enabled = true

  load_balancing {
    sample_size                 = 4
    successful_samples_required = 3
  }

}

resource "azurerm_cdn_frontdoor_origin_group" "download_link_origin_group" {
  count                    = var.enable_frontdoor ? 1 : 0
  name                     = "${var.repo_name}-${var.app_env}-download-link-origin-group"
  cdn_frontdoor_profile_id = var.backend_frontdoor_id
  session_affinity_enabled = false

  load_balancing {
    sample_size                 = 4
    successful_samples_required = 3
  }

}

resource "azurerm_cdn_frontdoor_origin" "backend_app_service_origin" {
  count                         = var.enable_frontdoor ? 1 : 0
  name                          = "${var.repo_name}-${var.app_env}-backend-origin"
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.backend_origin_group[0].id

  enabled                        = true
  host_name                      = module.backend_site.resource_uri
  http_port                      = 80
  https_port                     = 443
  origin_host_header             = module.backend_site.resource_uri
  priority                       = 1
  weight                         = 1000
  certificate_name_check_enabled = true
}

resource "azurerm_cdn_frontdoor_origin" "backend_download_app_service_origin" {
  count                         = var.enable_frontdoor ? 1 : 0
  name                          = "${var.repo_name}-${var.app_env}-backend-download-origin"
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.backend_download_origin_group[0].id

  enabled                        = true
  host_name                      = module.download_api_site.resource_uri
  http_port                      = 80
  https_port                     = 443
  origin_host_header             = module.download_api_site.resource_uri
  priority                       = 1
  weight                         = 1000
  certificate_name_check_enabled = true
}



resource "azurerm_cdn_frontdoor_origin" "backend_download_link_origin" {
  count                         = var.enable_frontdoor ? 1 : 0
  name                          = "${var.repo_name}-${var.app_env}-download-link-origin"
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.download_link_origin_group[0].id

  host_name                      = var.download_blob_host
  origin_host_header             = var.download_blob_host
  http_port                      = 80
  https_port                     = 443
  enabled                        = true
  priority                       = 1
  weight                         = 1000
  certificate_name_check_enabled = true

  private_link {
    request_message        = "Request access for Private Link Origin CDN Frontdoor"
    target_type            = "blob"
    location               = var.location
    private_link_target_id = var.download_blob_storage_account_id
  }
}

### Grant access to private link and download API
data "azurerm_resource_group" "storage" {
  name     = "${var.app_name}-storage"
  location = var.location
}

data "azurerm_storage_account" "download_blob_storage_account" {
  name                     = substr(lower(replace("${var.app_name}st", "-", "")), 0, 24)
  resource_group_name      = data.azurerm_resource_group.storage.name
}

resource "azurerm_storage_account_network_rules" "private_link_access" {
  storage_account_id = data.azurerm_storage_account.download_blob_storage_account.id

  default_action             = "deny"

  virtual_network_subnet_ids = [var.backend_subnet_id]

  private_link_access {
    endpoint_resource_id = azurerm_cdn_frontdoor_origin.backend_download_link_origin[0].id
  }

  private_link_access {
    endpoint_resource_id = module.download_api_site.resource_id
  }

}

resource "azurerm_cdn_frontdoor_route" "backend_route" {
  count                         = var.enable_frontdoor ? 1 : 0
  name                          = "${var.repo_name}-${var.app_env}-backend-fd"
  cdn_frontdoor_endpoint_id     = var.frontdoor_endpoint_id
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.backend_origin_group[0].id
  cdn_frontdoor_origin_ids      = [azurerm_cdn_frontdoor_origin.backend_app_service_origin[0].id]
  cdn_frontdoor_custom_domain_ids = [
    var.frontdoor_custom_domain_id
  ]

  cache {
    query_string_caching_behavior = "UseQueryString"
    compression_enabled = true
    content_types_to_compress = [ "application/json", "text/csv" ]
  }

  supported_protocols    = ["Http", "Https"]
  patterns_to_match      = ["/api/*","/graphql","/mcp"]
  forwarding_protocol    = "HttpsOnly"
  link_to_default_domain = true
  https_redirect_enabled = true
}

resource "azurerm_cdn_frontdoor_route" "backend_download_route" {
  count                         = var.enable_frontdoor ? 1 : 0
  name                          = "${var.repo_name}-${var.app_env}-backend-download-fd"
  cdn_frontdoor_endpoint_id     = var.frontdoor_endpoint_id
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.backend_download_origin_group[0].id
  cdn_frontdoor_origin_ids      = [azurerm_cdn_frontdoor_origin.backend_download_app_service_origin[0].id]
  cdn_frontdoor_custom_domain_ids = [
    var.frontdoor_custom_domain_id
  ]

  supported_protocols    = ["Http", "Https"]
  patterns_to_match      = ["/data-export"]
  forwarding_protocol    = "HttpsOnly"
  link_to_default_domain = true
  https_redirect_enabled = true
}

resource "azurerm_cdn_frontdoor_route" "download_link_route" {
  count                         = var.enable_frontdoor ? 1 : 0
  name                          = "${var.repo_name}-${var.app_env}-download-link-fd"
  cdn_frontdoor_endpoint_id     = var.frontdoor_endpoint_id
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.download_link_origin_group[0].id
  cdn_frontdoor_origin_ids      = [azurerm_cdn_frontdoor_origin.backend_download_link_origin[0].id]
  cdn_frontdoor_custom_domain_ids = [
    var.frontdoor_custom_domain_id
  ]

  supported_protocols    = ["Http", "Https"]
  patterns_to_match      = ["/datamart-packages/*"]
  forwarding_protocol    = "HttpsOnly"
  link_to_default_domain = true
  https_redirect_enabled = true
}

# Backend Autoscaler
resource "azurerm_monitor_autoscale_setting" "backend_autoscale" {
  name                = "${var.app_name}-backend-autoscale"
  resource_group_name = var.resource_group_name
  location            = var.location
  target_resource_id  = module.backend_plan.resource_id
  enabled             = var.enable_backend_autoscale
  profile {
    name = "default"
    capacity {
      default = 2
      minimum = 1
      maximum = var.backend_autoscale_max
    }
    rule {
      metric_trigger {
        metric_name        = "CpuPercentage"
        metric_resource_id = module.backend_plan.resource_id
        time_grain         = "PT1M"
        statistic          = "Average"
        time_window        = "PT5M"
        time_aggregation   = "Average"
        operator           = "GreaterThan"
        threshold          = 70
      }
      scale_action {
        direction = "Increase"
        type      = "ChangeCount"
        value     = "1"
        cooldown  = "PT1M"
      }
    }
    rule {
      metric_trigger {
        metric_name        = "CpuPercentage"
        metric_resource_id = module.backend_plan.resource_id
        time_grain         = "PT1M"
        statistic          = "Average"
        time_window        = "PT5M"
        time_aggregation   = "Average"
        operator           = "LessThan"
        threshold          = 30
      }
      scale_action {
        direction = "Decrease"
        type      = "ChangeCount"
        value     = "1"
        cooldown  = "PT1M"
      }
    }
  }
}

# Backend Autoscaler
resource "azurerm_monitor_autoscale_setting" "download_api_autoscale" {
  name                = "${var.app_name}-download-api-autoscale"
  resource_group_name = var.resource_group_name
  location            = var.location
  target_resource_id  = module.download_api_plan.resource_id
  enabled             = var.enable_backend_autoscale
  profile {
    name = "default"
    capacity {
      default = 2
      minimum = 1
      maximum = var.download_api_autoscale_max
    }
    rule {
      metric_trigger {
        metric_name        = "CpuPercentage"
        metric_resource_id = module.download_api_plan.resource_id
        time_grain         = "PT1M"
        statistic          = "Average"
        time_window        = "PT5M"
        time_aggregation   = "Average"
        operator           = "GreaterThan"
        threshold          = 70
      }
      scale_action {
        direction = "Increase"
        type      = "ChangeCount"
        value     = "1"
        cooldown  = "PT1M"
      }
    }
    rule {
      metric_trigger {
        metric_name        = "CpuPercentage"
        metric_resource_id = module.download_api_plan.resource_id
        time_grain         = "PT1M"
        statistic          = "Average"
        time_window        = "PT5M"
        time_aggregation   = "Average"
        operator           = "LessThan"
        threshold          = 30
      }
      scale_action {
        direction = "Decrease"
        type      = "ChangeCount"
        value     = "1"
        cooldown  = "PT1M"
      }
    }
  }
}

# ---------------------------------------------------------------------------
# Backend App Service Diagnostic Settings
# ---------------------------------------------------------------------------
# Routes all App Service log categories and platform metrics to Log Analytics.
#
# ── How to view logs in the Azure Portal ─────────────────────────────────────
# 1. Open the Log Analytics workspace in the Portal.
# 2. Click "Logs" in the left nav (under General).
# 3. Dismiss the query picker and paste any KQL below into the editor.
# 4. Adjust the time range picker (top-right) — ingestion lag is ~2-5 min.
# ---------------------------------------------------------------------------
#
# Log categories:
#
#  AppServiceHTTPLogs — IIS/HTTP access log: one row per inbound request with
#                       HTTP method, URI, status code, latency (ms), bytes
#                       transferred, client IP, and User-Agent.  Primary source
#                       for traffic analysis, SLA reporting, and diagnosing
#                       slow or failed requests.
#
#    KQL — recent requests:
#      AppServiceHTTPLogs
#      | project TimeGenerated, CsHost, CsMethod, CsUriStem, ScStatus,
#                TimeTaken, CIp
#      | order by TimeGenerated desc
#
#    KQL — 4xx/5xx error breakdown by path:
#      AppServiceHTTPLogs
#      | where ScStatus >= 400
#      | summarize count() by ScStatus, CsUriStem
#      | order by count_ desc
#
#  AppServiceConsoleLogs — stdout/stderr from the container process. Mirrors
#                          what `az webapp log tail` shows; needed for runtime
#                          debugging without SSH access.  Level is either
#                          "Informational" or "Error".
#
#    KQL — recent error output:
#      AppServiceConsoleLogs
#      | where Level == "Error"
#      | project TimeGenerated, Level, Host, ResultDescription, ContainerId
#      | order by TimeGenerated desc
#
#    KQL — log volume by level (5-minute buckets):
#      AppServiceConsoleLogs
#      | summarize count() by Level, bin(TimeGenerated, 5m)
#      | order by TimeGenerated desc
#
#  AppServiceAppLogs — structured application logs written through the App
#                      Service logging SDK (severity-filtered).  Requires SDK
#                      integration in the app; empty if the app writes only to
#                      stdout.  Fields: Level, Message, ExceptionClass, Method,
#                      Stacktrace, Host, ContainerId.
#
#    KQL — application errors and warnings:
#      AppServiceAppLogs
#      | where Level in ("Error", "Warning", "Critical")
#      | project TimeGenerated, Level, Message, ExceptionClass,
#                Method, Stacktrace, Host
#      | order by TimeGenerated desc
#
#    KQL — log count by severity:
#      AppServiceAppLogs
#      | summarize count() by Level
#      | order by count_ desc
#
#  AppServiceAuditLogs — records each SCM/FTP publishing authentication event.
#                        Fields: User, UserAddress, Protocol
#                        (FTP/FTPS/WebDeploy), OperationName.  Required for
#                        deployment access auditing.
#
#    KQL — recent publishing events:
#      AppServiceAuditLogs
#      | project TimeGenerated, OperationName, User, UserAddress, Protocol
#      | order by TimeGenerated desc
#
#    KQL — publishing activity by user:
#      AppServiceAuditLogs
#      | summarize count() by User, Protocol
#      | order by count_ desc
#
#  AppServicePlatformLogs — platform lifecycle events: container start/stop,
#                           health-check evictions, deployment slot swaps, and
#                           scaling operations.  OperationName is always
#                           "ContainerLogs"; Level: Informational/Error/Warning.
#
#    KQL — platform errors and warnings:
#      AppServicePlatformLogs
#      | where Level in ("Error", "Warning")
#      | project TimeGenerated, Level, OperationName, Message,
#                ContainerId, Host
#      | order by TimeGenerated desc
#
#    KQL — container restart timeline:
#      AppServicePlatformLogs
#      | where Message contains "starting" or Message contains "stopped"
#      | project TimeGenerated, Level, Message, Host
#      | order by TimeGenerated desc
#
#  AllMetrics — CPU %, memory %, HTTP queue length, response time, and
#               request counts as pre-aggregated time-series.  Used for
#               metric alert rules and autoscale observability.
#
#    KQL — average response time per 5-minute window:
#      AzureMetrics
#      | where ResourceProvider == "MICROSOFT.WEB"
#      | where MetricName == "AverageResponseTime"
#      | summarize avg(Average) by bin(TimeGenerated, 5m)
#      | order by TimeGenerated desc
#
#    KQL — CPU and memory utilisation:
#      AzureMetrics
#      | where ResourceProvider == "MICROSOFT.WEB"
#      | where MetricName in ("CpuTime", "MemoryWorkingSet")
#      | summarize avg(Average) by MetricName, bin(TimeGenerated, 5m)
#      | order by TimeGenerated desc
resource "azurerm_monitor_diagnostic_setting" "backend_diagnostics" {
  name                       = "${var.app_name}-backend-diagnostics"
  target_resource_id         = module.backend_site.resource_id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  # Per-request HTTP access log (method, URI, status, latency, client IP).
  # KQL: AppServiceHTTPLogs
  #      | project TimeGenerated, CsHost, CsMethod, CsUriStem, ScStatus, TimeTaken, CIp
  #      | order by TimeGenerated desc
  enabled_log {
    category = "AppServiceHTTPLogs"
  }

  # Container stdout/stderr — runtime errors and debug output.
  # KQL: AppServiceConsoleLogs | where Level == "Error"
  #      | project TimeGenerated, Level, Host, ResultDescription, ContainerId
  #      | order by TimeGenerated desc
  enabled_log {
    category = "AppServiceConsoleLogs"
  }

  # SDK-level structured application logs (Level, Message, ExceptionClass, Stacktrace).
  # KQL: AppServiceAppLogs | where Level in ("Error","Warning","Critical")
  #      | project TimeGenerated, Level, Message, ExceptionClass, Method, Stacktrace, Host
  #      | order by TimeGenerated desc
  enabled_log {
    category = "AppServiceAppLogs"
  }

  # SCM/FTP publishing authentication events (User, UserAddress, Protocol).
  # KQL: AppServiceAuditLogs
  #      | project TimeGenerated, OperationName, User, UserAddress, Protocol
  #      | order by TimeGenerated desc
  enabled_log {
    category = "AppServiceAuditLogs"
  }

  # Platform events: container restarts, health-check evictions, scaling.
  # KQL: AppServicePlatformLogs | where Level in ("Error","Warning")
  #      | project TimeGenerated, Level, OperationName, Message, ContainerId, Host
  #      | order by TimeGenerated desc
  enabled_log {
    category = "AppServicePlatformLogs"
  }

  # CPU, memory, HTTP queue, and response time metrics.
  # KQL: AzureMetrics | where ResourceProvider == "MICROSOFT.WEB"
  #      | where MetricName in ("CpuTime","MemoryWorkingSet","AverageResponseTime")
  #      | summarize avg(Average) by MetricName, bin(TimeGenerated, 5m)
  enabled_metric {
    category = "AllMetrics"
  }
}

resource "azurerm_monitor_diagnostic_setting" "download_api_diagnostics" {
  name                       = "${var.app_name}-download-api-diagnostics"
  target_resource_id         = module.download_api_site.resource_id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  # Per-request HTTP access log.
  enabled_log {
    category = "AppServiceHTTPLogs"
  }

  # Container stdout/stderr.
  enabled_log {
    category = "AppServiceConsoleLogs"
  }

  # Structured application logs.
  enabled_log {
    category = "AppServiceAppLogs"
  }

  # SCM/FTP publishing events.
  enabled_log {
    category = "AppServiceAuditLogs"
  }

  # Platform events (container restarts, health checks, scaling).
  enabled_log {
    category = "AppServicePlatformLogs"
  }

  # CPU, memory, response time, request count metrics.
  enabled_metric {
    category = "AllMetrics"
  }
}
