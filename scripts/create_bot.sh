#!/bin/bash
# Creates Teleport bot for Lambda IAM authentication

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

# Get bot name from environment or default
BOT_NAME="${TELEPORT_BOT_NAME:-tbot-lambda}"
ROLE_NAME="${TELEPORT_ROLE:-httpbin-access}"

echo "Creating Teleport bot for Lambda..."
echo "Bot name: $BOT_NAME"
echo "Role: $ROLE_NAME"
echo ""

# Get AWS Account ID dynamically using STS (works with SSO/Identity Center)
echo "Retrieving AWS Account ID..."
if AWS_ACCOUNT=$(aws sts get-caller-identity --query Account --output text 2>/dev/null); then
    echo "✓ Retrieved from AWS STS: $AWS_ACCOUNT"
else
    # Fallback: Try to extract from LAMBDA_ROLE_ARN
    LAMBDA_ROLE="${LAMBDA_ROLE_ARN:-}"
    if [ -n "$LAMBDA_ROLE" ]; then
        AWS_ACCOUNT=$(echo "$LAMBDA_ROLE" | grep -o 'arn:aws:iam::[0-9]*' | cut -d':' -f5)
        echo "✓ Extracted from LAMBDA_ROLE_ARN: $AWS_ACCOUNT"
    fi

    # If still empty, prompt user
    if [ -z "$AWS_ACCOUNT" ]; then
        read -p "Enter AWS Account ID: " AWS_ACCOUNT
        if [ -z "$AWS_ACCOUNT" ]; then
            echo "Error: AWS Account ID is required for IAM join method"
            exit 1
        fi
    fi
fi

echo "AWS Account: $AWS_ACCOUNT"
echo ""

# Create bot configuration
BOT_CONFIG=$(cat <<EOF
kind: bot
version: v1
metadata:
  name: ${BOT_NAME}
spec:
  roles:
    - ${ROLE_NAME}
EOF
)

# Create the bot
echo "Creating bot..."
echo "$BOT_CONFIG" | tctl create -f -

echo ""
echo "Bot created successfully!"
echo ""

# Create token for IAM join method
echo "Creating IAM join token..."

TOKEN_CONFIG=$(cat <<EOF
kind: token
version: v2
metadata:
  name: ${BOT_NAME}
spec:
  roles:
    - Bot
  join_method: iam
  bot_name: ${BOT_NAME}
  allow:
    - aws_account: "${AWS_ACCOUNT}"
EOF
)

echo "$TOKEN_CONFIG" | tctl create -f -

echo ""
echo "Token created successfully!"
echo ""
echo "Summary:"
echo "  Bot name: $BOT_NAME"
echo "  Role: $ROLE_NAME"
echo "  Join method: IAM"
echo "  Allowed AWS Account: $AWS_ACCOUNT"
echo ""
echo "The Lambda function with IAM role from account $AWS_ACCOUNT can now authenticate as this bot."
