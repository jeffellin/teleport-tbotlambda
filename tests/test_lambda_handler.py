"""
Unit tests for tbot Lambda function

Note: These are basic structure tests. Full integration tests require
Teleport infrastructure.
"""
import unittest
import json
from unittest.mock import patch
import sys
import os

# Add src to path
sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..', 'src'))


class TestLambdaHandler(unittest.TestCase):

    def test_missing_order_id(self):
        """Test handler returns 400 when orderId is missing"""
        from lambda_function import lambda_handler

        event = {}
        result = lambda_handler(event, None)

        self.assertEqual(result['statusCode'], 400)
        body = json.loads(result['body'])
        self.assertIn('error', body)
        self.assertIn('orderId', body['error'])

    @patch.dict(os.environ, {}, clear=True)
    def test_missing_teleport_proxy(self):
        """Test handler returns 500 when TELEPORT_PROXY not set"""
        from lambda_function import lambda_handler

        event = {'orderId': 'TEST-001'}
        result = lambda_handler(event, None)

        self.assertEqual(result['statusCode'], 500)
        body = json.loads(result['body'])
        self.assertIn('TELEPORT_PROXY', body['error'])

    @patch.dict(os.environ, {
        'TELEPORT_PROXY': 'proxy.example.com:443'
    }, clear=True)
    def test_missing_teleport_app(self):
        """Test handler returns 500 when TELEPORT_APP not set"""
        from lambda_function import lambda_handler

        event = {'orderId': 'TEST-002'}
        result = lambda_handler(event, None)

        self.assertEqual(result['statusCode'], 500)
        body = json.loads(result['body'])
        self.assertIn('TELEPORT_APP', body['error'])

    @patch.dict(os.environ, {
        'TELEPORT_PROXY': 'proxy.example.com:443',
        'TELEPORT_APP': 'test-app',
        'TELEPORT_BOT_NAME': 'test-bot'
    }, clear=True)
    def test_all_env_vars_present(self):
        """Test that handler doesn't fail on environment variable validation when all are set"""
        from lambda_function import lambda_handler

        event = {'orderId': 'TEST-003'}
        result = lambda_handler(event, None)

        # Should fail later in execution (tbot not found), not on env var validation
        # So status code should NOT be related to missing env vars
        body = json.loads(result['body'])
        if result['statusCode'] == 500:
            # Should be about tbot execution, not missing env vars
            self.assertNotIn('not configured', body.get('error', ''))


if __name__ == '__main__':
    unittest.main()
