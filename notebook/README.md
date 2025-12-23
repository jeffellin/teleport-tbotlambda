# Notebook Development Environment

This directory contains Jupyter notebooks for experimenting with the tbot Lambda function and AWS Bedrock AgentCore integration.

## Setup

The notebooks require dependencies that are separate from the main Lambda function (which has zero external dependencies).

### Create Virtual Environment

```bash
cd notebook
python -m venv venv-notebook
source venv-notebook/bin/activate  # On Windows: venv-notebook\Scripts\activate
pip install -r requirements-notebook.txt
```

### Launch Jupyter

```bash
jupyter notebook
```

## Files

- `agent-core-iam.ipynb` - **Main notebook** - Exposes the tbot-lambda function through AWS Bedrock AgentCore Gateway as MCP tools with IAM authentication
- `tbot_lambda_poc.ipynb` - POC testing tbot in oneshot mode to generate application credentials and access Teleport-protected applications
- `utils.py` - Utility functions for AWS Bedrock AgentCore Gateway integration (Cognito, IAM roles, Lambda deployment, DynamoDB, etc.)

## Requirements

The `requirements-notebook.txt` includes:
- AWS Bedrock AgentCore libraries
- Strands agents and tools
- boto3 for AWS SDK
- requests for HTTP operations (used by utils.py)
- jupyter for running notebooks
- python-dotenv for loading .env configuration
- uv package installer

These are NOT needed for the Lambda deployment, only for notebook experimentation.

## Using the agent-core-iam.ipynb Notebook

The `agent-core-iam.ipynb` notebook demonstrates the complete workflow:

1. **Loads configuration** from the parent directory's `.env` file
2. **Verifies** the tbot-lambda function is deployed
3. **Creates** an AgentCore Gateway with IAM authentication
4. **Exposes** the Lambda function as MCP tools
5. **Tests** the tools using a Strands agent with Amazon Bedrock models

### Prerequisites

- The tbot-lambda function must be deployed to AWS (use `scripts/deploy.sh`)
- AWS credentials with permissions for Bedrock, Lambda, IAM, and AgentCore
- The `.env` file in the parent directory must be configured

### What the notebook does

When you run the notebook, it will:
- Create an AgentCore Gateway with the tbot-lambda function as an MCP tool
- Set up IAM roles for gateway access
- Use a Strands agent to call the tool
- The Lambda function will:
  - Use tbot to authenticate to Teleport via AWS IAM
  - Access the Teleport-protected httpbin application
  - Return order details with Teleport JWT assertions
