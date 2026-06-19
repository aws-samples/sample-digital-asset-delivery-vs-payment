"""Health check endpoint for monitoring"""
import os
import json
import time


def handler(event, context):
    try:
        response = {
            "status": "healthy",
            "timestamp": int(time.time() * 1000),
            "version": "1.0.0",
            "service": "clearsettle-backend",
            "environment": os.environ.get("AWS_REGION", "unknown"),
        }
        
        return {
            "statusCode": 200,
            "headers": {
                "Content-Type": "application/json",
                "Access-Control-Allow-Origin": "*",
            },
            "body": json.dumps(response),
        }
    except Exception as e:
        return {
            "statusCode": 500,
            "headers": {
                "Content-Type": "application/json",
                "Access-Control-Allow-Origin": "*",
            },
            "body": json.dumps({
                "status": "unhealthy",
                "timestamp": int(time.time() * 1000),
            }),
        }
