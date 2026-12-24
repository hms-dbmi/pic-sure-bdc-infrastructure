data "aws_caller_identity" "current" {}

locals {
  ai_service_sonnet_profile_arn = "arn:aws:bedrock:us-east-1:${data.aws_caller_identity.current.account_id}:inference-profile/us.anthropic.claude-sonnet-5-6"
}

resource "aws_iam_instance_profile" "ai-service-deployment-profile" {
  name = "ai-service-deployment-profile-${var.target_stack}-${local.uniq_name}"
  role = aws_iam_role.ai-service-deployment-role.name
}

resource "aws_iam_role" "ai-service-deployment-role" {
  name               = "${local.project_no_space}-ai-service-deployment-role-${var.target_stack}-${local.uniq_name}"
  assume_role_policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Action": "sts:AssumeRole",
      "Principal": {
        "Service": "ec2.amazonaws.com"
      },
      "Effect": "Allow",
      "Sid": ""
    }
  ]
}
EOF
}

resource "aws_iam_role_policy" "ai-service-deployment-s3-policy" {
  name   = "ai-service-deployment-s3-policy-${var.target_stack}-${local.uniq_name}"
  role   = aws_iam_role.ai-service-deployment-role.id
  policy = <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Action": [
        "s3:GetObject"
      ],
      "Effect": "Allow",
      "Resource": [
        "arn:aws:s3:::${var.stack_s3_bucket}/${var.target_stack}/containers/pic-sure-ai-service.tar.gz",
        "arn:aws:s3:::${var.stack_s3_bucket}/${var.target_stack}/containers/pic-sure-sandbox.tar.gz"
      ]
    },{
      "Action": [
        "s3:GetObject"
      ],
      "Effect": "Allow",
      "Resource": "arn:aws:s3:::${var.stack_s3_bucket}/configs/ai-service/${var.target_stack}/ai-service.env"
    },{
      "Action": [
        "s3:GetObject"
      ],
      "Effect": "Allow",
      "Resource": "arn:aws:s3:::${var.stack_s3_bucket}/${var.target_stack}/scripts/deploy-ai-service.sh"
    },{
      "Action": [
        "s3:ListBucket"
      ],
      "Effect": "Allow",
      "Resource": "arn:aws:s3:::${var.stack_s3_bucket}",
      "Condition": {
        "StringLike": {
          "s3:prefix": [
            "${var.target_stack}/containers/*",
            "${var.target_stack}/scripts/*",
            "configs/ai-service/*"
          ]
        }
      }
    },{
      "Action": [
        "ec2:CreateTags"
      ],
      "Effect": "Allow",
      "Resource": "arn:aws:ec2:*:*:instance/*"
    },
    {
      "Sid": "SharedParameterAccess",
      "Effect": "Allow",
      "Action": [
        "ssm:GetParameter",
        "kms:Decrypt"
      ],
      "Resource": [
        "arn:aws:ssm:us-east-1:752463128620:parameter/org/srce/*",
        "arn:aws:kms:us-east-1:752463128620:key/3379fd31-06ba-45fc-bbb1-903665775ef8"
      ]
    }
  ]
}
EOF
}

# pic-sure-ai-service calls Bedrock with this role (default AWS SDK credential chain). The role allows every model that
# ai_service_bedrock_model_id in template-renderer accepts, so changing models needs only a new env file and a redeploy.
resource "aws_iam_role_policy" "ai-service-deployment-bedrock-policy" {
  name = "ai-service-deployment-bedrock-policy-${var.target_stack}-${local.uniq_name}"
  role = aws_iam_role.ai-service-deployment-role.id
  # Sonnet is an inference profile, which needs a grant on itself and on the model in every region it routes to.
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "InvokeKimiAndSonnetProfile"
        Effect = "Allow"
        Action = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
        Resource = [
          "arn:aws:bedrock:us-east-1::foundation-model/moonshotai.kimi-k2.5",
          local.ai_service_sonnet_profile_arn,
        ]
      },
      {
        Sid      = "InvokeSonnetThroughProfile"
        Effect   = "Allow"
        Action   = ["bedrock:InvokeModel", "bedrock:InvokeModelWithResponseStream"]
        Resource = [for region in ["us-east-1", "us-east-2", "us-west-2"] : "arn:aws:bedrock:${region}::foundation-model/anthropic.claude-sonnet-5-6"]
        Condition = {
          StringEquals = { "bedrock:InferenceProfileArn" = local.ai_service_sonnet_profile_arn }
        }
      },
    ]
  })
}

resource "aws_iam_role_policy_attachment" "attach-cloudwatch-server-policy-to-ai-service-role" {
  role       = aws_iam_role.ai-service-deployment-role.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

resource "aws_iam_role_policy_attachment" "attach-cloudwatch-ssm-policy-to-ai-service-role" {
  role       = aws_iam_role.ai-service-deployment-role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}
