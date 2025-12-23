#!/bin/bash
# Cleanup script to delete all resources created by the deployment scripts

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

# Load environment variables if .env exists
if [ -f "$PROJECT_ROOT/.env" ]; then
    source "$PROJECT_ROOT/.env"
fi

# Configuration
FUNCTION_NAME="${LAMBDA_FUNCTION_NAME:-tbot-lambda}"
BOT_NAME="${TELEPORT_BOT_NAME:-tbot-lambda}"
AWS_REGION="${AWS_REGION:-us-east-1}"

echo "================================================================================"
echo "CLEANUP SCRIPT - Deleting all resources created by deployment scripts"
echo "================================================================================"
echo ""
echo "This will delete:"
echo "  1. AWS Lambda function: $FUNCTION_NAME"
echo "  2. Teleport bot and token: $BOT_NAME"
echo "  3. Local tbot binary"
echo ""
read -p "Are you sure you want to continue? (yes/no): " CONFIRM

if [ "$CONFIRM" != "yes" ]; then
    echo "Cleanup cancelled."
    exit 0
fi

echo ""
echo "================================================================================"
echo "Step 1: Deleting AWS Lambda Function"
echo "================================================================================"

# Check AWS credentials
if ! aws sts get-caller-identity &>/dev/null; then
    echo "✗ Error: Unable to authenticate with AWS"
    echo "  Please ensure you have valid AWS credentials configured."
    exit 1
fi

# Delete Lambda function
echo "Checking for Lambda function: $FUNCTION_NAME"
if aws lambda get-function --function-name "$FUNCTION_NAME" --region "$AWS_REGION" &>/dev/null; then
    echo "Deleting Lambda function: $FUNCTION_NAME"
    aws lambda delete-function \
        --function-name "$FUNCTION_NAME" \
        --region "$AWS_REGION"
    echo "✓ Lambda function deleted: $FUNCTION_NAME"
else
    echo "ⓘ Lambda function not found: $FUNCTION_NAME (already deleted or never created)"
fi

echo ""
echo "================================================================================"
echo "Step 2: Deleting Teleport Bot and Token"
echo "================================================================================"

# Check if tctl is available
if ! command -v tctl &>/dev/null; then
    echo "⚠ Warning: tctl not found - skipping Teleport bot/token deletion"
    echo "  To delete manually, run:"
    echo "    tctl rm token/$BOT_NAME"
    echo "    tctl rm bot/$BOT_NAME"
else
    # Delete token
    echo "Deleting Teleport token: $BOT_NAME"
    if tctl rm "token/$BOT_NAME" 2>/dev/null; then
        echo "✓ Teleport token deleted: $BOT_NAME"
    else
        echo "ⓘ Teleport token not found: $BOT_NAME (already deleted or never created)"
    fi

    # Delete bot
    echo "Deleting Teleport bot: $BOT_NAME"
    if tctl rm "bot/$BOT_NAME" 2>/dev/null; then
        echo "✓ Teleport bot deleted: $BOT_NAME"
    else
        echo "ⓘ Teleport bot not found: $BOT_NAME (already deleted or never created)"
    fi
fi

echo ""
echo "================================================================================"
echo "Step 3: Deleting Lambda Execution IAM Role (if created by deploy script)"
echo "================================================================================"

ROLE_NAME="${FUNCTION_NAME}-execution-role"

# Check if the role exists
if aws iam get-role --role-name "$ROLE_NAME" --region "$AWS_REGION" &>/dev/null; then
    echo "Deleting IAM role: $ROLE_NAME"

    # Delete inline policies first
    INLINE_POLICIES=$(aws iam list-role-policies --role-name "$ROLE_NAME" --query 'PolicyNames' --output text)
    for policy in $INLINE_POLICIES; do
        echo "  Deleting inline policy: $policy"
        aws iam delete-role-policy \
            --role-name "$ROLE_NAME" \
            --policy-name "$policy"
    done

    # Detach managed policies
    MANAGED_POLICIES=$(aws iam list-attached-role-policies --role-name "$ROLE_NAME" --query 'AttachedPolicies[].PolicyArn' --output text)
    for policy_arn in $MANAGED_POLICIES; do
        echo "  Detaching managed policy: $policy_arn"
        aws iam detach-role-policy \
            --role-name "$ROLE_NAME" \
            --policy-arn "$policy_arn"
    done

    # Delete the role
    aws iam delete-role --role-name "$ROLE_NAME"
    echo "✓ IAM role deleted: $ROLE_NAME"
else
    echo "ⓘ IAM role not found: $ROLE_NAME (using external role or already deleted)"
fi

echo ""
echo "================================================================================"
echo "Step 4: Cleaning up local files"
echo "================================================================================"

# Delete tbot binary
if [ -f "$PROJECT_ROOT/bin/tbot" ]; then
    echo "Deleting tbot binary: $PROJECT_ROOT/bin/tbot"
    rm -f "$PROJECT_ROOT/bin/tbot"
    echo "✓ tbot binary deleted"
else
    echo "ⓘ tbot binary not found (already deleted or never downloaded)"
fi

# Delete deployment package if it exists
if [ -f "$PROJECT_ROOT/lambda-deployment.zip" ]; then
    echo "Deleting deployment package: $PROJECT_ROOT/lambda-deployment.zip"
    rm -f "$PROJECT_ROOT/lambda-deployment.zip"
    echo "✓ Deployment package deleted"
else
    echo "ⓘ Deployment package not found"
fi

echo ""
echo "================================================================================"
echo "CLEANUP COMPLETE"
echo "================================================================================"
echo ""
echo "Resources deleted:"
echo "  ✓ Lambda function: $FUNCTION_NAME (if existed)"
echo "  ✓ Teleport bot and token: $BOT_NAME (if tctl available)"
echo "  ✓ Lambda execution IAM role: $ROLE_NAME (if created by deploy script)"
echo "  ✓ Local tbot binary and deployment package"
echo ""
echo "Resources NOT deleted (manage these separately):"
echo "  - External IAM roles (if LAMBDA_ROLE_ARN was specified in .env)"
echo "  - CloudWatch log groups for the Lambda function"
echo "  - .env configuration file"
echo ""
echo "To delete CloudWatch logs manually:"
echo "  aws logs delete-log-group --log-group-name /aws/lambda/$FUNCTION_NAME --region $AWS_REGION"
echo ""