"""SNS helpers for Lambda functions"""
import os
import json
import boto3

sns_client = boto3.client("sns")
TOPIC_ARN = os.environ.get("NOTIFICATION_TOPIC_ARN", "")


def publish_trade_notification(
    trade_id: str,
    buyer: str,
    seller: str,
    asset_amount: str,
    stablecoin_amount: str,
) -> None:
    import time
    
    message = json.dumps({
        "tradeId": trade_id,
        "buyer": buyer,
        "seller": seller,
        "assetAmount": asset_amount,
        "stablecoinAmount": stablecoin_amount,
        "timestamp": int(time.time() * 1000),
    })
    
    sns_client.publish(
        TopicArn=TOPIC_ARN,
        Message=message,
        Subject=f"ClearSettle: New Trade {trade_id[:10]}...",
        MessageAttributes={
            "tradeId": {"DataType": "String", "StringValue": trade_id},
            "buyer": {"DataType": "String", "StringValue": buyer},
            "seller": {"DataType": "String", "StringValue": seller},
        },
    )
