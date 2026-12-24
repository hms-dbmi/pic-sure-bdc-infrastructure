resource "aws_s3_object" "hpds_auth_env" {
  count = var.render_auth_hpds ? 1 : 0

  bucket = var.stack_s3_bucket
  key    = "configs/hpds/${var.target_stack}/auth-hpds.env"
  content = templatefile("${path.module}/templates/hpds-auth.env.tftpl", {
    environment_name       = var.environment_name
    target_stack           = var.target_stack
    env_private_dns_name   = var.env_private_dns_name
    picsure_internal_token = var.picsure_internal_token
    sample_min_size        = var.sample_min_size
  })

  content_type           = "text/plain"
  server_side_encryption = "AES256"

  lifecycle {
    precondition {
      condition     = var.picsure_internal_token != ""
      error_message = "picsure_internal_token is empty; auth-hpds.env would publish a blank PICSURE_INTERNAL_TOKEN and every PFB export would fail. Check the render job's TF_VAR_picsure_internal_token export."
    }
  }
}

resource "aws_s3_object" "hpds_open_env" {
  count = var.render_open_hpds ? 1 : 0

  bucket  = var.stack_s3_bucket
  key     = "configs/hpds/${var.target_stack}/open-hpds.env"
  content = templatefile("${path.module}/templates/hpds-open.env.tftpl", {})

  content_type           = "text/plain"
  server_side_encryption = "AES256"
}

resource "aws_s3_object" "visualization_env" {
  count = var.render_visualization ? 1 : 0

  bucket = var.stack_s3_bucket
  key    = "configs/pic-sure-visualization/${var.target_stack}/visualization.env"
  # No stack/DNS interpolation: visualization now reaches pic-sure-hpds-query-service by podman DNS on the
  # shared network, so the template carries no per-stack HPDS host.
  content = templatefile("${path.module}/templates/visualization.env.tftpl", {
    logging_api_key        = var.logging_api_key
    picsure_internal_token = var.picsure_internal_token
  })

  content_type           = "text/plain"
  server_side_encryption = "AES256"

  lifecycle {
    precondition {
      condition     = var.picsure_internal_token != ""
      error_message = "picsure_internal_token is empty; visualization.env would publish a blank PICSURE_INTERNAL_TOKEN and visualization could not call the query service's /internal endpoints. Check the render job's TF_VAR_picsure_internal_token export."
    }
    precondition {
      condition     = var.logging_api_key != ""
      error_message = "logging_api_key is empty; check the render job's TF_VAR_logging_api_key export."
    }
  }
}

# picsure_application_token and query_service_internal_token must be byte-identical
# across gateway.env, operations.env, and query.env.

resource "aws_s3_object" "gateway_env" {
  count  = var.render_gateway ? 1 : 0
  bucket = var.stack_s3_bucket
  key    = "configs/gateway/${var.target_stack}/gateway.env"
  content = templatefile("${path.module}/templates/gateway.env.tftpl", {
    target_stack                      = var.target_stack
    env_private_dns_name              = var.env_private_dns_name
    picsure_token_introspection_token = var.picsure_token_introspection_token
    logging_api_key                   = var.logging_api_key
    include_open_hpds                 = var.include_open_hpds
    picsure_application_token         = var.picsure_application_token
    query_service_internal_token      = var.query_service_internal_token
    mcp_service_token                 = var.mcp_service_token
    mcp_service_token_previous        = var.mcp_service_token_previous
    ai_service_token                  = var.ai_service_token
    ai_service_token_previous         = var.ai_service_token_previous
    rate_limit_enabled                = var.rate_limit_enabled
    rate_limit_trusted_proxies        = local.rate_limit_trusted_proxies
  })

  content_type           = "text/plain"
  server_side_encryption = "AES256"

  lifecycle {
    precondition {
      condition     = var.picsure_token_introspection_token != ""
      error_message = "picsure_token_introspection_token is empty; gateway.env would publish a blank TOKEN_INTROSPECTION_TOKEN, PSAMA rejects the gateway's introspection calls, and users see 502 on every authenticated route. Check the render job's TF_VAR_picsure_token_introspection_token export."
    }
    precondition {
      condition     = var.picsure_application_token != ""
      error_message = "picsure_application_token is empty; check the render job's TF_VAR_picsure_application_token export."
    }
    precondition {
      condition     = var.query_service_internal_token != ""
      error_message = "query_service_internal_token is empty; check the render job's TF_VAR_query_service_internal_token export."
    }
    precondition {
      condition     = var.logging_api_key != ""
      error_message = "logging_api_key is empty; check the render job's TF_VAR_logging_api_key export."
    }
  }
}

resource "aws_s3_object" "operations_env" {
  count  = var.render_operations ? 1 : 0
  bucket = var.stack_s3_bucket
  key    = "configs/operations/${var.target_stack}/operations.env"
  content = templatefile("${path.module}/templates/operations.env.tftpl", {
    picsure_db_host              = var.picsure_db_host
    app_user_secret_name         = var.app_user_secret_name
    picsure_application_token    = var.picsure_application_token
    query_service_internal_token = var.query_service_internal_token
    logging_api_key              = var.logging_api_key
  })

  content_type           = "text/plain"
  server_side_encryption = "AES256"

  lifecycle {
    precondition {
      condition     = var.picsure_db_host != ""
      error_message = "picsure_db_host is empty; check the render job's TF_VAR_picsure_db_host export."
    }
    precondition {
      condition     = var.app_user_secret_name != ""
      error_message = "app_user_secret_name is empty; operations.env would name no secret and the datasource could not authenticate. Check the render job's TF_VAR_app_user_secret_name export."
    }
    precondition {
      condition     = var.picsure_application_token != ""
      error_message = "picsure_application_token is empty; check the render job's TF_VAR_picsure_application_token export."
    }
    precondition {
      condition     = var.query_service_internal_token != ""
      error_message = "query_service_internal_token is empty; check the render job's TF_VAR_query_service_internal_token export."
    }
  }
}

resource "aws_s3_object" "query_env" {
  count  = var.render_query ? 1 : 0
  bucket = var.stack_s3_bucket
  key    = "configs/query/${var.target_stack}/query.env"
  content = templatefile("${path.module}/templates/query.env.tftpl", {
    target_stack                 = var.target_stack
    env_private_dns_name         = var.env_private_dns_name
    aggregate_obfuscation_salt   = var.aggregate_obfuscation_salt
    picsure_application_token    = var.picsure_application_token
    query_service_internal_token = var.query_service_internal_token
    picsure_internal_token       = var.picsure_internal_token
    include_open_hpds            = var.include_open_hpds
  })

  content_type           = "text/plain"
  server_side_encryption = "AES256"

  lifecycle {
    precondition {
      condition     = var.picsure_internal_token != ""
      error_message = "picsure_internal_token is empty; query.env would publish a blank PICSURE_INTERNAL_TOKEN and the query service would reject every /internal call. Check the render job's TF_VAR_picsure_internal_token export."
    }
    precondition {
      condition     = var.picsure_application_token != ""
      error_message = "picsure_application_token is empty; check the render job's TF_VAR_picsure_application_token export."
    }
    precondition {
      condition     = var.query_service_internal_token != ""
      error_message = "query_service_internal_token is empty; check the render job's TF_VAR_query_service_internal_token export."
    }
    precondition {
      condition     = var.aggregate_obfuscation_salt != ""
      error_message = "aggregate_obfuscation_salt is empty; check the render job's TF_VAR_aggregate_obfuscation_salt export."
    }
  }
}

resource "aws_s3_object" "mcp_env" {
  count  = var.render_mcp ? 1 : 0
  bucket = var.stack_s3_bucket
  key    = "configs/mcp/${var.target_stack}/mcp.env"
  content = templatefile("${path.module}/templates/mcp.env.tftpl", {
    env_public_dns_name            = var.env_public_dns_name
    mcp_enabled                    = var.mcp_enabled
    mcp_service_token              = var.mcp_service_token
    logging_api_key                = var.logging_api_key
    mcp_adapter_python_min_version = var.mcp_adapter_python_min_version
    mcp_adapter_r_tag              = var.mcp_adapter_r_tag
  })

  content_type           = "text/plain"
  server_side_encryption = "AES256"

  lifecycle {
    precondition {
      condition     = var.mcp_service_token != ""
      error_message = "mcp_service_token is empty; check the render job's TF_VAR_mcp_service_token export."
    }
    precondition {
      condition     = var.env_public_dns_name != ""
      error_message = "env_public_dns_name is empty; check the render job's -var=env_public_dns_name argument, which it takes from the env_public_dns_name controller global."
    }
    precondition {
      condition     = var.logging_api_key != ""
      error_message = "logging_api_key is empty; check the render job's TF_VAR_logging_api_key export."
    }
  }
}

resource "aws_s3_object" "ai_service_env" {
  count  = var.render_ai_service ? 1 : 0
  bucket = var.stack_s3_bucket
  key    = "configs/ai-service/${var.target_stack}/ai-service.env"
  content = templatefile("${path.module}/templates/ai-service.env.tftpl", {
    target_stack         = var.target_stack
    env_private_dns_name = var.env_private_dns_name
    ai_service_token   = var.ai_service_token
    ai_service_enabled = var.ai_service_enabled
    bedrock_region     = var.ai_service_bedrock_region
    bedrock_model_id   = var.ai_service_bedrock_model_id
    workbench_enabled  = var.ai_workbench_enabled
    sandbox_image      = var.ai_workbench_sandbox_image
    logging_api_key    = var.logging_api_key
  })

  content_type           = "text/plain"
  server_side_encryption = "AES256"

  lifecycle {
    precondition {
      condition     = var.ai_service_token != ""
      error_message = "ai_service_token is empty; check the render job's TF_VAR_ai_service_token export."
    }
    precondition {
      condition     = var.logging_api_key != ""
      error_message = "logging_api_key is empty; check the render job's TF_VAR_logging_api_key export."
    }
    precondition {
      condition     = !var.ai_workbench_enabled || (var.ai_service_enabled && var.ai_workbench_sandbox_image != "")
      error_message = "ai_workbench_enabled also needs ai_service_enabled and ai_workbench_sandbox_image."
    }
  }
}

# picsure-dictionary.env carries no target_stack segment, so one object serves every stack
# and a change to it reaches every stack at once. deploy-dictionary.sh fetches that path;
# changing it breaks every deploy.

resource "aws_s3_object" "logging_env" {
  count  = var.render_logging ? 1 : 0
  bucket = var.stack_s3_bucket
  key    = "configs/pic-sure-logging/logging.env"
  content = templatefile("${path.module}/templates/logging.env.tftpl", {
    logging_api_key  = var.logging_api_key
    environment_name = var.environment_name
  })

  content_type           = "text/plain"
  server_side_encryption = "AES256"

  lifecycle {
    precondition {
      condition     = var.logging_api_key != ""
      error_message = "logging_api_key is empty; check the render job's TF_VAR_logging_api_key export."
    }
  }
}

resource "aws_s3_object" "dictionary_env" {
  count  = var.render_dictionary ? 1 : 0
  bucket = var.stack_s3_bucket
  key    = "configs/picsure-dictionary/picsure-dictionary.env"
  content = templatefile("${path.module}/templates/picsure-dictionary.env.tftpl", {
    dictionary_datasource_url      = var.dictionary_datasource_url
    dictionary_datasource_username = var.dictionary_datasource_username
    logging_api_key                = var.logging_api_key
    picsure_internal_token         = var.picsure_internal_token
  })

  content_type           = "text/plain"
  server_side_encryption = "AES256"

  lifecycle {
    precondition {
      condition     = var.picsure_internal_token != ""
      error_message = "picsure_internal_token is empty; picsure-dictionary.env would publish a blank PICSURE_INTERNAL_TOKEN and the dictionary would reject every /internal call. Check the render job's TF_VAR_picsure_internal_token export."
    }
    precondition {
      condition     = var.dictionary_datasource_url != ""
      error_message = "dictionary_datasource_url is empty; check the render job's TF_VAR_dictionary_datasource_url export."
    }
    precondition {
      condition     = var.dictionary_datasource_username != ""
      error_message = "dictionary_datasource_username is empty; check the render job's TF_VAR_dictionary_datasource_username export."
    }
    precondition {
      condition     = var.logging_api_key != ""
      error_message = "logging_api_key is empty; check the render job's TF_VAR_logging_api_key export."
    }
  }
}
