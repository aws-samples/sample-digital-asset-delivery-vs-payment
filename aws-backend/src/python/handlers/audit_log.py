"""Audit log Lambda handler"""
import json
import time

from shared.dynamodb import TableNames
from shared.response import success, error
from boto3.dynamodb.conditions import Key


def handler(event, context):
    try:
        method = event.get("httpMethod", "").upper()
        
        if method == "GET":
            return handle_get(event)
        
        return error("Method not allowed", 405)
    
    except Exception as e:
        print(f"AuditLog error: {e}")
        return error("Internal server error", 500)


def handle_get(event):
    from shared.dynamodb import dynamodb, scan_items
    
    trade_id = (event.get("pathParameters") or {}).get("tradeId")
    query_params = event.get("queryStringParameters") or {}
    
    if trade_id:
        table = dynamodb.Table(TableNames.AUDIT_LOG)
        response = table.query(
            KeyConditionExpression=Key("tradeId").eq(trade_id),
        )
        return success({"records": response.get("Items", [])})
    
    if query_params.get("tradeId"):
        table = dynamodb.Table(TableNames.AUDIT_LOG)
        response = table.query(
            KeyConditionExpression=Key("tradeId").eq(query_params["tradeId"]),
        )
        return success({"records": response.get("Items", [])})
    
    # No filter - return all audit records (sorted by timestamp desc)
    records = scan_items(TableNames.AUDIT_LOG)
    records.sort(key=lambda r: r.get("timestamp", 0), reverse=True)
    return success({"records": records[:100]})  # Limit to 100 most recent
