"""DynamoDB helpers for Lambda functions"""
import os
import boto3
from boto3.dynamodb.conditions import Key, Attr
from typing import Any, Optional

dynamodb = boto3.resource("dynamodb")


class TableNames:
    PARTICIPANTS = os.environ.get("PARTICIPANTS_TABLE", "ClearSettle-Participants")
    TRADES = os.environ.get("TRADES_TABLE", "ClearSettle-Trades")
    AUDIT_LOG = os.environ.get("AUDIT_LOG_TABLE", "ClearSettle-AuditLog")
    COMPLIANCE_CHECKS = os.environ.get("COMPLIANCE_CHECKS_TABLE", "ClearSettle-ComplianceChecks")
    LISTINGS = os.environ.get("LISTINGS_TABLE", "ClearSettle-Listings")


def put_item(table_name: str, item: dict) -> dict:
    table = dynamodb.Table(table_name)
    table.put_item(Item=item)
    return item


def get_item(table_name: str, key: dict) -> Optional[dict]:
    table = dynamodb.Table(table_name)
    response = table.get_item(Key=key)
    return response.get("Item")


def query_items(
    table_name: str,
    index_name: Optional[str],
    key_condition_expression: str,
    expression_attribute_values: dict,
    expression_attribute_names: Optional[dict] = None,
) -> list:
    table = dynamodb.Table(table_name)
    
    kwargs = {
        "KeyConditionExpression": key_condition_expression,
        "ExpressionAttributeValues": expression_attribute_values,
    }
    
    if index_name:
        kwargs["IndexName"] = index_name
    
    if expression_attribute_names:
        kwargs["ExpressionAttributeNames"] = expression_attribute_names
    
    # Build proper Key condition
    response = table.query(**kwargs)
    return response.get("Items", [])


def update_item(
    table_name: str,
    key: dict,
    update_expression: str,
    expression_attribute_values: dict,
    expression_attribute_names: Optional[dict] = None,
) -> dict:
    table = dynamodb.Table(table_name)
    
    kwargs = {
        "Key": key,
        "UpdateExpression": update_expression,
        "ExpressionAttributeValues": expression_attribute_values,
        "ReturnValues": "ALL_NEW",
    }
    
    if expression_attribute_names:
        kwargs["ExpressionAttributeNames"] = expression_attribute_names
    
    response = table.update_item(**kwargs)
    return response.get("Attributes", {})


def scan_items(table_name: str) -> list:
    table = dynamodb.Table(table_name)
    response = table.scan()
    return response.get("Items", [])


def delete_item(table_name: str, key: dict) -> None:
    table = dynamodb.Table(table_name)
    table.delete_item(Key=key)
