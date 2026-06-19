"""Create trade Lambda handler"""
import json
import re
import uuid
import time

from shared.dynamodb import put_item, TableNames
from shared.sns import publish_trade_notification
from shared.response import success, error
from shared.types import TradeStatus

ETH_ADDRESS_REGEX = re.compile(r"^0x[0-9a-fA-F]{40}$")
DEFAULT_TIMEOUT_SECONDS = 86400  # 24 hours
MIN_TIMEOUT_SECONDS = 3600  # 1 hour
MAX_TIMEOUT_SECONDS = 604800  # 7 days


def generate_bytes32_trade_id() -> str:
    uuid_hex = uuid.uuid4().hex
    return "0x" + uuid_hex.ljust(64, "0")


def validate_request(body: dict) -> str | None:
    if not body.get("buyer") or not ETH_ADDRESS_REGEX.match(body["buyer"]):
        return "Invalid buyer address"
    if not body.get("seller") or not ETH_ADDRESS_REGEX.match(body["seller"]):
        return "Invalid seller address"
    if body["buyer"].lower() == body["seller"].lower():
        return "Buyer and seller must be different addresses"
    if not body.get("assetToken") or not ETH_ADDRESS_REGEX.match(body["assetToken"]):
        return "Invalid assetToken address"
    
    try:
        asset_amount = float(body.get("assetAmount", 0))
        if asset_amount <= 0:
            return "assetAmount must be a positive number"
    except (ValueError, TypeError):
        return "assetAmount must be a positive number"
    
    if not body.get("stablecoin") or not ETH_ADDRESS_REGEX.match(body["stablecoin"]):
        return "Invalid stablecoin address"
    
    try:
        stablecoin_amount = float(body.get("stablecoinAmount", 0))
        if stablecoin_amount <= 0:
            return "stablecoinAmount must be a positive number"
    except (ValueError, TypeError):
        return "stablecoinAmount must be a positive number"
    
    timeout = body.get("timeoutSeconds")
    if timeout is not None:
        if timeout < MIN_TIMEOUT_SECONDS or timeout > MAX_TIMEOUT_SECONDS:
            return f"timeoutSeconds must be between {MIN_TIMEOUT_SECONDS} and {MAX_TIMEOUT_SECONDS}"
    
    return None


def handler(event, context):
    try:
        if not event.get("body"):
            return error("Request body is required", 400)
        
        try:
            body = json.loads(event["body"])
        except json.JSONDecodeError:
            return error("Invalid JSON in request body", 400)
        
        validation_error = validate_request(body)
        if validation_error:
            return error(validation_error, 400)
        
        trade_id = generate_bytes32_trade_id()
        now = int(time.time() * 1000)
        timeout_seconds = body.get("timeoutSeconds", DEFAULT_TIMEOUT_SECONDS)
        
        trade = {
            "tradeId": trade_id,
            "buyer": body["buyer"].lower(),
            "seller": body["seller"].lower(),
            "assetToken": body["assetToken"].lower(),
            "assetAmount": body["assetAmount"],
            "stablecoin": body["stablecoin"].lower(),
            "stablecoinAmount": body["stablecoinAmount"],
            "status": TradeStatus.PENDING.value,
            "buyerDeposited": False,
            "sellerDeposited": False,
            "createdAt": now,
            "expiresAt": now + timeout_seconds * 1000,
        }
        
        put_item(TableNames.TRADES, trade)
        
        # Send SNS notification
        try:
            publish_trade_notification(
                trade_id,
                trade["buyer"],
                trade["seller"],
                trade["assetAmount"],
                trade["stablecoinAmount"],
            )
        except Exception as e:
            print(f"SNS notification failed: {e}")
        
        return success(trade, 201)
    
    except Exception as e:
        print(f"CreateTrade error: {e}")
        return error("Internal server error", 500)
