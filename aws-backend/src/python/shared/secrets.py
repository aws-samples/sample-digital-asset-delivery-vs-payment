"""Retrieve secrets from AWS Secrets Manager with Lambda-lifecycle caching."""
import json
import os
import boto3

_cache = {}


def get_private_key() -> str:
    """Return the Ethereum private key, cached for the lifetime of the Lambda container."""
    if "private_key" not in _cache:
        arn = os.environ["PRIVATE_KEY_SECRET_ARN"]
        client = boto3.client("secretsmanager")
        resp = client.get_secret_value(SecretId=arn)
        _cache["private_key"] = json.loads(resp["SecretString"])["PRIVATE_KEY"]
    return _cache["private_key"]
