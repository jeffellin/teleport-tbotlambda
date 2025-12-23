#!/bin/bash
# Creates Lambda deployment package with tbot binary

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_ROOT"

# Check tbot binary exists
if [ ! -f "bin/tbot" ]; then
    echo "Error: tbot binary not found. Run scripts/download_tbot.sh first"
    exit 1
fi

# Create deployment package
echo "Creating Lambda deployment package..."
rm -f lambda-deployment.zip

# Add Lambda function code (put at root of ZIP to become /var/task/lambda_function.py)
zip -j lambda-deployment.zip src/lambda_function.py

# Add tbot binary to root of package (becomes /var/task/tbot in Lambda)
zip -j lambda-deployment.zip bin/tbot

# Show package contents
echo -e "\nPackage contents:"
unzip -l lambda-deployment.zip

# Show package size
PACKAGE_SIZE=$(du -h lambda-deployment.zip | cut -f1)
echo -e "\nPackage size: $PACKAGE_SIZE"

echo -e "\nDeployment package created: lambda-deployment.zip"
