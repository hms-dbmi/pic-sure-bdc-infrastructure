# RATE_LIMIT_TRUSTED_PROXIES lists the hops in front of the gateway: httpd, in the stack VPC's private1 subnets, and
# the ALB, in the a-stack VPC's public subnets. They are looked up the way app-infrastructure/locals.tf finds them,
# so the list follows the stack being rendered. 10.89.0.0/24 is the gateway's podman network, which Terraform does
# not manage.

data "aws_vpc" "stack" {
  count = var.render_gateway ? 1 : 0

  filter {
    name   = "tag:Name"
    values = ["*-picsure-${var.environment_name}-${var.target_stack}-vpc"]
  }
  filter {
    name   = "tag:ApplicationName"
    values = [var.env_project]
  }

  lifecycle {
    precondition {
      condition     = var.env_project != ""
      error_message = "env_project is empty; a gateway render finds the stack's subnets by it. Pass the Jenkins global env_project to the render job's terraform apply."
    }
  }
}

data "aws_vpc" "alb" {
  count = var.render_gateway ? 1 : 0

  filter {
    name   = "tag:Name"
    values = ["*-picsure-${var.environment_name}-a-vpc"]
  }
  filter {
    name   = "tag:ApplicationName"
    values = [var.env_project]
  }

  lifecycle {
    precondition {
      condition     = var.env_project != ""
      error_message = "env_project is empty; a gateway render finds the ALB's subnets by it. Pass the Jenkins global env_project to the render job's terraform apply."
    }
  }
}

data "aws_subnets" "httpd" {
  count = var.render_gateway ? 1 : 0

  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.stack[0].id]
  }
  filter {
    name   = "tag:Name"
    values = ["*private1*"]
  }
}

data "aws_subnets" "alb" {
  count = var.render_gateway ? 1 : 0

  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.alb[0].id]
  }
  filter {
    name   = "tag:Name"
    values = ["*public*"]
  }
}

data "aws_subnet" "trusted_proxy" {
  for_each = toset(concat(flatten(data.aws_subnets.httpd[*].ids), flatten(data.aws_subnets.alb[*].ids)))
  id       = each.value
}

locals {
  rate_limit_trusted_proxies = join(",", concat(sort(distinct([for s in data.aws_subnet.trusted_proxy : s.cidr_block])), ["10.89.0.0/24"]))
}
