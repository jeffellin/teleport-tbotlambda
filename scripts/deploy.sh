#!/bin/bash
# Deploys tbot Lambda function to AWS

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

# Set AWS region (from environment or default)
export AWS_REGION="${AWS_REGION:-us-east-1}"
export AWS_PAGER=""

# Check AWS credentials
echo "Checking AWS credentials..."
if ! aws sts get-caller-identity &>/dev/null; then
    echo "Error: Unable to authenticate with AWS"
    echo "Please ensure you have valid AWS credentials configured."
    echo ""
    echo "You can configure credentials using one of these methods:"
    echo "  1. AWS CLI: aws configure"
    echo "  2. Environment variables: AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY"
    echo "  3. AWS SSO: aws sso login --profile <profile-name>"
    echo "  4. IAM role (if running on EC2/ECS)"
    echo ""
    echo "Current AWS_REGION: $AWS_REGION"
    exit 1
fi

# Display AWS identity
CALLER_IDENTITY=$(aws sts get-caller-identity --output json)
AWS_ACCOUNT=$(echo "$CALLER_IDENTITY" | grep -o '"Account": "[^"]*' | cut -d'"' -f4)
AWS_USER=$(echo "$CALLER_IDENTITY" | grep -o '"Arn": "[^"]*' | cut -d'"' -f4)
echo "Authenticated as: $AWS_USER"
echo "AWS Account: $AWS_ACCOUNT"
echo "AWS Region: $AWS_REGION"
echo ""

# Configuration
FUNCTION_NAME="${LAMBDA_FUNCTION_NAME:-tbot-lambda}"
RUNTIME="python3.13"
ARCHITECTURE="x86_64"
HANDLER="lambda_function.lambda_handler"
TIMEOUT=30
MEMORY_SIZE=256
ROLE_ARN="${LAMBDA_ROLE_ARN}"

# Get owner email (from parameter, environment variable, or prompt)
OWNER_EMAIL="${1:-${OWNER_EMAIL:-}}"
if [ -z "$OWNER_EMAIL" ]; then
    read -p "Enter owner email for teleport/owner tag: " OWNER_EMAIL
    if [ -z "$OWNER_EMAIL" ]; then
        echo "Error: Owner email is required"
        exit 1
    fi
fi

# Environment variables from .env or prompt
TELEPORT_PROXY="${TELEPORT_PROXY:-}"
TELEPORT_APP="${TELEPORT_APP:-}"
TELEPORT_BOT_NAME="${TELEPORT_BOT_NAME:-$FUNCTION_NAME}"

if [ -z "$TELEPORT_PROXY" ]; then
    read -p "Enter TELEPORT_PROXY (e.g., proxy.example.com:443): " TELEPORT_PROXY
fi

if [ -z "$TELEPORT_APP" ]; then
    read -p "Enter TELEPORT_APP name: " TELEPORT_APP
fi

if [ -z "$TELEPORT_BOT_NAME" ]; then
    read -p "Enter TELEPORT_BOT_NAME (defaults to function name): " TELEPORT_BOT_NAME
    TELEPORT_BOT_NAME="${TELEPORT_BOT_NAME:-$FUNCTION_NAME}"
fi

# Create or verify Lambda execution role
ROLE_NAME="${FUNCTION_NAME}-execution-role"

if [ -z "$ROLE_ARN" ]; then
    echo "No LAMBDA_ROLE_ARN specified - will create execution role: $ROLE_NAME"

    # Check if role already exists
    if aws iam get-role --role-name "$ROLE_NAME" &>/dev/null; then
        echo "✓ IAM role already exists: $ROLE_NAME"
        ROLE_ARN=$(aws iam get-role --role-name "$ROLE_NAME" --query 'Role.Arn' --output text)
    else
        echo "Creating IAM execution role: $ROLE_NAME"

        # Create trust policy document
        TRUST_POLICY=$(cat <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Service": "lambda.amazonaws.com"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
EOF
)

        # Create the role
        ROLE_ARN=$(aws iam create-role \
            --role-name "$ROLE_NAME" \
            --assume-role-policy-document "$TRUST_POLICY" \
            --description "Execution role for $FUNCTION_NAME Lambda function" \
            --query 'Role.Arn' \
            --output text)

        echo "✓ Created IAM role: $ROLE_NAME"

        # Create inline policy for CloudWatch Logs
        LOGS_POLICY=$(cat <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": "logs:CreateLogGroup",
      "Resource": "arn:aws:logs:${AWS_REGION}:${AWS_ACCOUNT}:*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "logs:CreateLogStream",
        "logs:PutLogEvents"
      ],
      "Resource": "arn:aws:logs:${AWS_REGION}:${AWS_ACCOUNT}:log-group:/aws/lambda/${FUNCTION_NAME}:*"
    }
  ]
}
EOF
)

        # Attach inline policy
        aws iam put-role-policy \
            --role-name "$ROLE_NAME" \
            --policy-name "${FUNCTION_NAME}-logs-policy" \
            --policy-document "$LOGS_POLICY"

        echo "✓ Attached CloudWatch Logs policy"

        # Wait for role to be available
        echo "Waiting for IAM role to propagate (10 seconds)..."
        sleep 10
    fi

    echo "Using role ARN: $ROLE_ARN"
    echo ""
fi

# Package the Lambda
echo "Creating deployment package..."
bash "$SCRIPT_DIR/package.sh"

# Check if function exists
FUNCTION_EXISTS=$(aws lambda get-function --function-name "$FUNCTION_NAME" 2>&1 || true)

if echo "$FUNCTION_EXISTS" | grep -q "ResourceNotFoundException"; then
    echo "Creating new Lambda function: $FUNCTION_NAME"

    aws lambda create-function \
        --function-name "$FUNCTION_NAME" \
        --runtime "$RUNTIME" \
        --architectures "$ARCHITECTURE" \
        --role "$ROLE_ARN" \
        --handler "$HANDLER" \
        --timeout "$TIMEOUT" \
        --memory-size "$MEMORY_SIZE" \
        --zip-file "fileb://$PROJECT_ROOT/lambda-deployment.zip" \
        --environment "Variables={TELEPORT_PROXY=$TELEPORT_PROXY,TELEPORT_APP=$TELEPORT_APP,TELEPORT_BOT_NAME=$TELEPORT_BOT_NAME}" \
        --tags "instance_metadata_tagging_req=true" \
        --tags "teleport.dev/creator=$OWNER_EMAIL" \
        --description "Teleport tbot Lambda for application access with IAM join method"

    echo "Lambda function created successfully"
else
    echo "Updating existing Lambda function: $FUNCTION_NAME"

    # Update function code
    aws lambda update-function-code \
        --function-name "$FUNCTION_NAME" \
        --zip-file "fileb://$PROJECT_ROOT/lambda-deployment.zip"

    echo "Waiting for code update to complete..."
    aws lambda wait function-updated --function-name "$FUNCTION_NAME"

    # Update function configuration
    aws lambda update-function-configuration \
        --function-name "$FUNCTION_NAME" \
        --runtime "$RUNTIME" \
        --handler "$HANDLER" \
        --timeout "$TIMEOUT" \
        --memory-size "$MEMORY_SIZE" \
        --environment "Variables={TELEPORT_PROXY=$TELEPORT_PROXY,TELEPORT_APP=$TELEPORT_APP,TELEPORT_BOT_NAME=$TELEPORT_BOT_NAME}"

    echo "Waiting for configuration update to complete..."
    aws lambda wait function-updated --function-name "$FUNCTION_NAME"

    # Update tags
    FUNCTION_ARN=$(aws lambda get-function --function-name "$FUNCTION_NAME" --query 'Configuration.FunctionArn' --output text)
    aws lambda tag-resource \
        --resource "$FUNCTION_ARN" \
        --tags "teleport/owner=$OWNER_EMAIL"

    echo "Lambda function updated successfully"
fi

echo -e "\nDeployment complete!"
echo "Function name: $FUNCTION_NAME"
echo "Runtime: $RUNTIME"
echo "Architecture: $ARCHITECTURE"
echo "Owner: $OWNER_EMAIL"
