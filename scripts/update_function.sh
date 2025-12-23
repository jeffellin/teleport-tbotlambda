#!/bin/bash
# Updates existing Lambda function code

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

echo "AWS Region: $AWS_REGION"
echo ""

FUNCTION_NAME="${LAMBDA_FUNCTION_NAME:-tbot-lambda}"

# Ensure package exists
if [ ! -f "$PROJECT_ROOT/lambda-deployment.zip" ]; then
    echo "Creating deployment package..."
    bash "$SCRIPT_DIR/package.sh"
fi

echo "Updating Lambda function code: $FUNCTION_NAME"

aws lambda update-function-code \
    --function-name "$FUNCTION_NAME" \
    --zip-file "fileb://$PROJECT_ROOT/lambda-deployment.zip"

echo "Waiting for update to complete..."
aws lambda wait function-updated --function-name "$FUNCTION_NAME"

echo "Lambda function updated successfully"
