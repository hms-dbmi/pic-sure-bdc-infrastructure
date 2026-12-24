variable "stack_s3_bucket" {
  description = "S3 bucket for deployment artifacts and configuration"
  type        = string
}

variable "environment_name" {
  description = "The name of the environment (e.g., dev, staging, prod)"
  type        = string
}

variable "target_stack" {
  description = "The target stack identifier (e.g., a, b)"
  type        = string
}

variable "env_private_dns_name" {
  description = "The private DNS name for the environment"
  type        = string
}

variable "render_auth_hpds" {
  description = "Whether to render and upload the auth HPDS env file"
  type        = bool
  default     = false
}

variable "render_open_hpds" {
  description = "Whether to render and upload the open HPDS env file"
  type        = bool
  default     = false
}

variable "render_visualization" {
  description = "Whether to render and upload the visualization env file"
  type        = bool
  default     = false
}

variable "render_gateway" {
  description = "Whether to render and upload the gateway env file"
  type        = bool
  default     = false
}

variable "render_operations" {
  description = "Whether to render and upload the operations env file"
  type        = bool
  default     = false
}

variable "render_query" {
  description = "Whether to render and upload the query env file"
  type        = bool
  default     = false
}

variable "picsure_token_introspection_token" {
  description = "PSAMA_APPLICATION service JWT for gateway token introspection"
  type        = string
  default     = ""
  sensitive   = true
}

variable "picsure_application_token" {
  description = "Shared application token consumed by gateway.env, operations.env, and query.env"
  type        = string
  default     = ""
  sensitive   = true
}

variable "query_service_internal_token" {
  description = "Internal query-service token consumed by gateway.env, operations.env, and query.env"
  type        = string
  default     = ""
  sensitive   = true
}

variable "mcp_service_token" {
  description = "Service token the gateway presents to pic-sure-mcp, consumed by gateway.env and mcp.env"
  type        = string
  default     = ""
  sensitive   = true
}

variable "mcp_service_token_previous" {
  description = "Previous service token the gateway still accepts during rotation, consumed by gateway.env"
  type        = string
  default     = ""
  sensitive   = true
}

variable "env_public_dns_name" {
  description = "The public DNS name of the environment, used as the pic-sure-mcp adapter base URL"
  type        = string
  default     = ""
}

variable "mcp_adapter_python_min_version" {
  description = "Oldest picsure Python adapter release the code pic-sure-mcp generates supports; blank lets pic-sure-mcp use its built-in default"
  type        = string
  default     = ""
}

variable "mcp_enabled" {
  description = "Whether pic-sure-mcp serves /mcp (MCP_ENABLED). Off unless an environment turns it on."
  type        = bool
  default     = false
}

variable "mcp_adapter_r_tag" {
  description = "R adapter release tag the R code pic-sure-mcp generates installs; blank lets pic-sure-mcp use its built-in default"
  type        = string
  default     = ""
}

variable "render_mcp" {
  description = "Whether to render and upload the pic-sure-mcp env file"
  type        = bool
  default     = false
}

variable "ai_service_token" {
  description = "Service token pic-sure-ai-service presents to the gateway on /mcp calls, consumed by gateway.env and ai-service.env"
  type        = string
  default     = ""
  sensitive   = true
}

variable "ai_service_token_previous" {
  description = "Previous AI service token the gateway still accepts during rotation, consumed by gateway.env"
  type        = string
  default     = ""
  sensitive   = true
}

variable "ai_service_enabled" {
  description = "Whether pic-sure-ai-service registers its chat endpoint (AI_ENABLED). Off unless an environment turns it on."
  type        = bool
  default     = false
}

variable "ai_service_bedrock_region" {
  description = "AWS region of the Bedrock endpoint pic-sure-ai-service calls"
  type        = string
  default     = "us-east-1"

  validation {
    condition     = var.ai_service_bedrock_region == "us-east-1"
    error_message = "ai_service_bedrock_region must be us-east-1; the instance role in ai-service-iam.tf allows no other region."
  }
}

variable "ai_service_bedrock_model_id" {
  description = "Bedrock model id pic-sure-ai-service uses. Kimi stays in us-east-1; Bedrock may also run Sonnet in us-east-2 or us-west-2. A new model must be added to the role in ai-service-iam.tf too"
  type        = string
  default     = "moonshotai.kimi-k2.5"

  validation {
    condition = contains([
      "moonshotai.kimi-k2.5",
      "us.anthropic.claude-sonnet-5-6",
    ], var.ai_service_bedrock_model_id)
    error_message = "ai_service_bedrock_model_id must be moonshotai.kimi-k2.5 or us.anthropic.claude-sonnet-5-6. Bedrock has no in-region Claude in us-east-1, so the Claude ids need the us. prefix."
  }
}

variable "ai_workbench_enabled" {
  description = "Whether pic-sure-ai-service registers the analysis workbench (AI_WORKBENCH_ENABLED). Needs ai_service_enabled and ai_workbench_sandbox_image."
  type        = bool
  default     = false
}

variable "ai_workbench_sandbox_image" {
  description = "Image id (sha256:...) of the sandbox image loaded on the AI service host. Required when the workbench is on."
  type        = string
  default     = ""

  validation {
    condition     = var.ai_workbench_sandbox_image == "" || can(regex("^sha256:[0-9a-f]{64}$", var.ai_workbench_sandbox_image))
    error_message = "ai_workbench_sandbox_image must be a full image id: sha256: and 64 hex digits."
  }
}

variable "render_ai_service" {
  description = "Whether to render and upload the pic-sure-ai-service env file"
  type        = bool
  default     = false
}

variable "picsure_internal_token" {
  description = "Shared secret sent as X-PIC-SURE-INTERNAL-TOKEN on /internal calls. Consumed by auth-hpds.env, picsure-dictionary.env, query.env and visualization.env, and must be byte-identical in all four. picsure-dictionary.env is one object for every stack, so every stack's auth-hpds.env, query.env and visualization.env have to carry the same value."
  type        = string
  default     = ""
  sensitive   = true
}

variable "aggregate_obfuscation_salt" {
  description = "Aggregate obfuscation salt consumed by query.env"
  type        = string
  default     = ""
  sensitive   = true
}

variable "sample_min_size" {
  description = "Least number of participants in a sample dataset export, rendered as SAMPLE_MIN_SIZE in auth-hpds.env. A cohort of this size or smaller is exported whole. Must be a whole number of at least 1."
  type        = number
  default     = 100

  validation {
    condition     = var.sample_min_size >= 1 && floor(var.sample_min_size) == var.sample_min_size
    error_message = "sample_min_size must be a whole number of at least 1; auth HPDS refuses to start with any other SAMPLE_MIN_SIZE."
  }
}

variable "logging_api_key" {
  description = "API key for the pic-sure-logging service"
  type        = string
  default     = ""
  sensitive   = true
}

variable "app_user_secret_name" {
  description = "Secrets Manager secret id for the picsure app DB user. operations.env passes it to the Secrets Manager JDBC driver as the username; this module never reads the secret."
  type        = string
  default     = ""
}

variable "picsure_db_host" {
  description = "picsure MySQL host (host or host:port); operations.env wraps it into the jdbc-secretsmanager URL"
  type        = string
  default     = ""
}

variable "include_open_hpds" {
  description = "Whether open access is enabled (drives GATEWAY_OPEN_ACCESS_ENABLED)"
  type        = bool
  # Fail closed: open (unauthenticated) access must be opted into explicitly. A
  # missing -var must never silently enable GATEWAY_OPEN_ACCESS_ENABLED.
  default = false
}

variable "render_logging" {
  description = "Whether to render and upload the pic-sure-logging env file"
  type        = bool
  default     = false
}

variable "render_dictionary" {
  description = "Whether to render and upload the picsure-dictionary env file"
  type        = bool
  default     = false
}

# The bdc profile uses the AWS Secrets Manager PostgreSQL JDBC driver, so
# dictionary_datasource_username holds a secret id rather than a username. The driver
# reads the real username and password out of that secret. No database password belongs
# in this module.

variable "dictionary_datasource_url" {
  description = "Bare database host for picsure-dictionary; application-bdc.properties wraps it into the jdbc-secretsmanager URL"
  type        = string
  default     = ""
}

variable "dictionary_datasource_username" {
  description = "Secrets Manager secret id holding the picsure-dictionary database credentials"
  type        = string
  default     = ""
}

variable "rate_limit_enabled" {
  description = "Turns on the gateway's open-access rate limiter (RATE_LIMIT_ENABLED). The Jenkins Render PIC-SURE Configuration job does not pass this yet; setting it needs a job change."
  type        = bool
  default     = false
}

variable "env_project" {
  description = "The Jenkins global env_project, which the stack VPCs carry as their ApplicationName tag. A gateway render needs it to find the subnets of httpd and the ALB for RATE_LIMIT_TRUSTED_PROXIES. The Jenkins Render PIC-SURE Configuration job must export it as TF_VAR_env_project; a -var would break renders of revisions that do not declare it."
  type        = string
  default     = ""
}
