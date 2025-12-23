# Teleport tbot Lambda Function

AWS Lambda function that uses Teleport's tbot in oneshot mode to authenticate and access Teleport-protected applications.

## Overview

This Lambda function:
- Uses tbot v17.x to generate Teleport application credentials
- Authenticates using AWS IAM join method (no static tokens required)
- Makes authenticated requests to Teleport-protected applications
- Returns transaction details with Teleport JWT assertions

## Architecture

- **Runtime:** Python 3.13
- **Architecture:** x86_64
- **Timeout:** 30 seconds
- **Memory:** 256MB
- **Dependencies:** Python standard library only

## Prerequisites

1. **AWS CLI** installed and configured with valid credentials
   - Run `aws configure` or use AWS SSO
   - The deploy script will verify credentials before deployment
2. **Teleport bot** configured with IAM join method (created by `create_bot.sh`)
3. **Teleport proxy** and application access configured

**Note:** The Lambda execution IAM role is now created automatically by `deploy.sh` unless you specify `LAMBDA_ROLE_ARN` in your `.env` file.

## Setup

### 1. Clone and Configure

```bash
git clone https://github.com/jeffellin/teleport-tbotlambda
cd teleport-tbotlambda
cp .env.example .env
# Edit .env with your configuration
```

### 2. Create Teleport Bot

Create a bot in Teleport with IAM join method:

```bash
source .env
bash scripts/create_bot.sh
```

This script will:
- Create a bot in Teleport with the configured name
- Assign the specified role (defaults to `httpbin-access`)
- Create an IAM join token allowing your AWS account to authenticate
- Configure the bot to accept authentication from your Lambda's IAM role

**Prerequisites:**
- You must have `tctl` installed and authenticated to your Teleport cluster
- You need permissions to create bots and tokens in Teleport

### 3. Download tbot Binary

```bash
bash scripts/download_tbot.sh
```

This downloads the Linux x86_64 tbot binary compatible with AWS Lambda.

### 4. Deploy Lambda Function

Before deploying, source your `.env` file to load environment variables:

```bash
source .env
```

Then deploy the Lambda function:

```bash
# Option 1: With email parameter
bash scripts/deploy.sh your-email@example.com

# Option 2: Interactive (will prompt for values)
bash scripts/deploy.sh
```

**Note:** If you don't source the `.env` file, the deploy script will prompt you interactively for required values like `OWNER_EMAIL`, `TELEPORT_PROXY`, and `TELEPORT_APP`.

The deployment script will:
- Create the deployment package
- Create Lambda execution IAM role (if `LAMBDA_ROLE_ARN` is not set)
  - Role name: `${LAMBDA_FUNCTION_NAME}-execution-role`
  - Permissions: CloudWatch Logs (CreateLogGroup, CreateLogStream, PutLogEvents)
- Check if the Lambda function exists
- Create a new function or update existing one
- Set the `teleport/owner` tag with your email
- Configure environment variables

## Project Structure

```
tbot-lambda/
├── src/
│   └── lambda_function.py      # Main Lambda handler
├── scripts/
│   ├── create_bot.sh           # Create Teleport bot with IAM join
│   ├── download_tbot.sh        # Download tbot binary
│   ├── deploy.sh               # Deploy to AWS
│   ├── package.sh              # Create deployment package
│   ├── update_function.sh      # Update existing function
│   └── cleanup.sh              # Delete all deployed resources
├── notebook/
│   ├── agent-core-iam.ipynb    # AgentCore Gateway integration demo
│   ├── utils.py                # Utility functions for AWS services
│   └── requirements-notebook.txt # Notebook dependencies
├── bin/
│   └── tbot                    # tbot binary (downloaded, gitignored)
├── tests/
│   ├── __init__.py
│   ├── test_lambda_handler.py  # Unit tests
│   └── test_event.json         # Sample test event
├── config/
│   └── lambda-config.json      # Lambda configuration template
├── .gitignore                  # Excludes secrets and binaries
├── .env.example                # Environment variable template
├── requirements.txt            # Python dependencies (empty)
└── README.md                   # This file
```

## Environment Variables

### Deployment Configuration (.env file)

- **AWS_REGION**: AWS region for Lambda deployment (e.g., `us-east-1`)
- **AWS_PROFILE**: AWS SSO/CLI profile to use (optional, retrieved from environment)
- **AWS_ACCOUNT_ID**: AWS account ID (retrieved dynamically via AWS STS)
- **LAMBDA_FUNCTION_NAME**: Name of the Lambda function (default: `tbot-lambda`)
- **LAMBDA_ROLE_ARN**: IAM role ARN for Lambda execution (optional - if not set, `deploy.sh` creates a role named `${LAMBDA_FUNCTION_NAME}-execution-role`)
- **OWNER_EMAIL**: Email address for resource tagging (required)
- **TELEPORT_PROXY**: Teleport proxy address (e.g., `proxy.example.com:443`)
- **TELEPORT_APP**: Name of Teleport application
- **TELEPORT_BOT_NAME**: Bot name configured in Teleport (optional, defaults to Lambda function name)
- **TELEPORT_ROLE**: Teleport role to assign to the bot (default: `httpbin-access`)
- **TELEPORT_VERSION**: Version of tbot to download (default: `17.7.6`)

### Lambda Runtime Environment

The Lambda function requires these environment variables at runtime (set automatically during deployment):

- **TELEPORT_PROXY**: Teleport proxy address (e.g., `proxy.example.com:443`)
- **TELEPORT_APP**: Name of Teleport application
- **TELEPORT_BOT_NAME**: Bot name configured in Teleport (optional, defaults to Lambda function name)

### IAM Join Method

This Lambda uses Teleport's IAM join method, which provides several security benefits:
- No static tokens to manage or rotate
- Uses AWS IAM credentials automatically available in the Lambda execution environment
- The Lambda's IAM role ARN must be configured in your Teleport bot's allow rules

## Usage

### Invoke Lambda

```bash
aws lambda invoke \
    --function-name tbot-lambda \
    --cli-binary-format raw-in-base64-out \
    --payload '{"orderId": "ORD-12345"}' \
    response.json

cat response.json
```

**Note:** The `--cli-binary-format raw-in-base64-out` flag is required for AWS CLI v2 to accept raw JSON payloads.

### Expected Response

```json
{
  "statusCode": 200,
  "body": "{\"orderId\": \"ORD-12345\", \"transactionId\": \"eyJhbGc...\"}"
}
```

### Error Responses

- **400**: Missing orderId in request
- **500**: Missing required environment variables
- **500**: tbot execution failure
- **500**: Credentials not generated
- **HTTP error codes**: From application requests

## Development

### Run Unit Tests

```bash
cd tests
python test_lambda_handler.py
```

### Update Function Code

After making changes to the Lambda function:

```bash
bash scripts/update_function.sh
```

### Local Testing

You can test the Lambda handler locally by importing and calling it:

```python
import json
import sys
import os

# Set required environment variables
os.environ['TELEPORT_PROXY'] = 'proxy.example.com:443'
os.environ['TELEPORT_APP'] = 'your-app-name'
os.environ['TELEPORT_BOT_NAME'] = 'tbot-lambda'

# Add src to path
sys.path.insert(0, 'src')

from lambda_function import lambda_handler

# Create test event
event = {"orderId": "TEST-001"}

# Test
result = lambda_handler(event, None)
print(json.dumps(result, indent=2))
```

## Security

- **No hardcoded secrets**: All sensitive values via environment variables
- **IAM authentication**: Uses AWS IAM instead of static tokens
- **tbot binary**: Excluded from git via `.gitignore`
- **Oneshot mode**: tbot generates ephemeral credentials
- **Lambda /tmp**: Credentials stored in Lambda's ephemeral storage

### Security Best Practices

1. Store `.env` file securely and never commit it
2. Configure your Teleport bot with specific IAM role ARNs in the allow rules
3. Use IAM roles with least privilege for Lambda execution
4. Monitor CloudWatch logs for unusual activity
5. Restrict network access using VPC configuration if needed

## Troubleshooting

### tbot Execution Fails

Check CloudWatch Logs for detailed error output. Common issues:

- **IAM role not authorized**: Verify the Lambda's IAM role ARN is in the Teleport bot's allow rules
- **Network connectivity**: Ensure Lambda has network access to Teleport proxy
- **Bot not configured**: Verify bot is properly configured in Teleport with IAM join method
- **Invalid bot name**: Ensure TELEPORT_BOT_NAME matches the bot configured in Teleport

### Timeout Errors

If tbot or application requests take longer than 30 seconds:

```bash
aws lambda update-function-configuration \
    --function-name tbot-lambda \
    --timeout 60
```

### Memory Issues

If the function runs out of memory:

```bash
aws lambda update-function-configuration \
    --function-name tbot-lambda \
    --memory-size 512
```

### Missing tbot Binary

If you get "tbot binary not found" error:

```bash
bash scripts/download_tbot.sh
bash scripts/package.sh
```

### Lambda Not Found

Ensure the function name matches your configuration:

```bash
export LAMBDA_FUNCTION_NAME=your-function-name
bash scripts/deploy.sh your-email@example.com
```

## Deployment Workflow

### Initial Deployment

1. Configure environment variables in `.env`
2. Create Teleport bot: `source .env && bash scripts/create_bot.sh`
3. Download tbot binary: `bash scripts/download_tbot.sh`
4. Source environment variables: `source .env`
5. Deploy: `bash scripts/deploy.sh your-email@example.com`

### Update Code

1. Make changes to `src/lambda_function.py`
2. Run: `bash scripts/update_function.sh`

### Update Configuration

To update environment variables or other settings:

```bash
aws lambda update-function-configuration \
    --function-name tbot-lambda \
    --environment "Variables={TELEPORT_PROXY=new-proxy.com:443,TELEPORT_APP=new-app,TELEPORT_BOT_NAME=new-bot-name}"
```

### Cleanup

To delete all resources created by the deployment scripts:

```bash
source .env
bash scripts/cleanup.sh
```

This will remove:
- AWS Lambda function
- Lambda execution IAM role (if created automatically by `deploy.sh`)
- Teleport bot and token (requires `tctl`)
- Local tbot binary and deployment package

**Note:** If you specified `LAMBDA_ROLE_ARN` in `.env` to use an external role, that role will NOT be deleted.

To also delete CloudWatch logs:

```bash
aws logs delete-log-group --log-group-name /aws/lambda/tbot-lambda --region $AWS_REGION
```

## References

- [Teleport Documentation](https://goteleport.com/docs/)
- [Teleport Machine ID (tbot)](https://goteleport.com/docs/machine-id/introduction/)
- [AWS Lambda Python](https://docs.aws.amazon.com/lambda/latest/dg/lambda-python.html)
- Based on notebook: `amazon-bedrock-agentcore-samples/.../tbot_lambda_poc.ipynb`

## License

This project is provided as-is for use with Teleport and AWS Lambda.
