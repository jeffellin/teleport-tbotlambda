"""
AWS Lambda function that uses Teleport's tbot to authenticate and access
Teleport-protected applications.

This function:
1. Uses tbot in oneshot mode to generate temporary application credentials
2. Authenticates using AWS IAM join method
3. Makes authenticated requests to Teleport-protected applications
4. Returns transaction details with Teleport JWT assertions

Required environment variables:
  - TELEPORT_PROXY: Teleport proxy address (e.g., 'proxy.example.com:443')
  - TELEPORT_APP: Application name in Teleport
  - TELEPORT_BOT_NAME: Bot name configured in Teleport (optional, defaults to function name)

Expected event:
  - orderId: The order ID to process
"""

import subprocess
import os
import ssl
import urllib.request
import json
import shutil


def lambda_handler(event, context):
    """
    Lambda handler that uses tbot to get Teleport application credentials
    and makes authenticated requests to the application.
    """
    # Get orderId from input
    order_id = event.get('orderId')
    if not order_id:
        return {
            'statusCode': 400,
            'body': json.dumps({'error': 'orderId is required'})
        }

    # Configuration from environment
    proxy_addr = os.environ.get('TELEPORT_PROXY')
    app_name = os.environ.get('TELEPORT_APP')
    bot_name = os.environ.get('TELEPORT_BOT_NAME', context.function_name if context else 'tbot-lambda')

    if not proxy_addr:
        return {
            'statusCode': 500,
            'body': json.dumps({'error': 'TELEPORT_PROXY not configured'})
        }

    if not app_name:
        return {
            'statusCode': 500,
            'body': json.dumps({'error': 'TELEPORT_APP not configured'})
        }

    # Paths
    tbot_source = '/var/task/tbot'
    tbot_path = '/tmp/tbot'
    data_dir = '/tmp/tbot-data'
    certs_dir = '/tmp/tbot-certs'
    config_file = '/tmp/tbot-config.yaml'

    # Copy tbot to /tmp and make it executable (since /var/task is read-only)
    try:
        if not os.path.exists(tbot_path):
            shutil.copy2(tbot_source, tbot_path)
        os.chmod(tbot_path, 0o755)
    except Exception as e:
        return {
            'statusCode': 500,
            'body': json.dumps({'error': f'Failed to prepare tbot binary: {str(e)}'})
        }

    # Clean and create directories
    for dir_path in [data_dir, certs_dir]:
        if os.path.exists(dir_path):
            shutil.rmtree(dir_path)
        os.makedirs(dir_path, exist_ok=True)

    # Create tbot config file for IAM join method
    config_content = f"""version: v2
oneshot: true
proxy_server: {proxy_addr}
onboarding:
  join_method: iam
  token: {bot_name}
storage:
  type: directory
  path: {data_dir}
services:
  - type: application
    app_name: {app_name}
    destination:
      type: directory
      path: {certs_dir}
"""

    with open(config_file, 'w') as f:
        f.write(config_content)

    # Run tbot to generate credentials
    try:
        tbot_result = subprocess.run(
            [tbot_path, 'start', '-c', config_file],
            capture_output=True,
            text=True,
            timeout=30
        )
    except subprocess.TimeoutExpired:
        return {
            'statusCode': 500,
            'body': json.dumps({'error': 'tbot execution timed out after 30 seconds'})
        }
    except Exception as e:
        return {
            'statusCode': 500,
            'body': json.dumps({'error': f'tbot execution failed: {str(e)}'})
        }

    if tbot_result.returncode != 0:
        return {
            'statusCode': 500,
            'body': json.dumps({
                'error': 'tbot failed',
                'stdout': tbot_result.stdout,
                'stderr': tbot_result.stderr
            })
        }

    # Verify credentials exist
    cert_file = os.path.join(certs_dir, 'tlscert')
    key_file = os.path.join(certs_dir, 'key')

    if not (os.path.exists(cert_file) and os.path.exists(key_file)):
        return {
            'statusCode': 500,
            'body': json.dumps({'error': 'Credentials not generated'})
        }

    # Build app URL
    proxy_domain = proxy_addr.split(':')[0]
    app_url = f"https://{app_name}.{proxy_domain}/get"

    try:
        # Create SSL context with client cert
        ctx = ssl.create_default_context()
        ctx.load_cert_chain(certfile=cert_file, keyfile=key_file)

        req = urllib.request.Request(app_url)
        req.add_header('User-Agent', 'tbot-lambda/1.0')

        response = urllib.request.urlopen(req, context=ctx, timeout=30)
        body = response.read().decode()

        # Parse the httpbin response
        httpbin_response = json.loads(body)

        # Extract the Teleport-Jwt-Assertion from headers
        transaction_id = httpbin_response.get('headers', {}).get('Teleport-Jwt-Assertion', '')

        return {
            'statusCode': 200,
            'body': json.dumps({
                'orderId': order_id,
                'transactionId': transaction_id
            })
        }

    except urllib.error.HTTPError as e:
        return {
            'statusCode': e.code,
            'body': json.dumps({'error': f'HTTP {e.code}: {e.reason}'})
        }
    except Exception as e:
        return {
            'statusCode': 500,
            'body': json.dumps({'error': str(e)})
        }
