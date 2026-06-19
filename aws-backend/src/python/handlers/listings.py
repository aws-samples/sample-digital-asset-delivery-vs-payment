"""Listings Lambda handler - manages asset listings marketplace"""
import json
import uuid
import time
import re
from typing import Any

from shared.dynamodb import put_item, get_item, scan_items, delete_item, TableNames
from shared.response import success, error
from shared.blockchain import create_trade_on_chain


def log_audit(trade_id: str, action: str, actor: str = "SYSTEM", details: dict = None, tx_hash: str = None):
    """Log an audit record for a trade action."""
    record = {
        "tradeId": trade_id,
        "timestamp": int(time.time() * 1000),
        "action": action,
        "actor": actor,
        "details": details or {},
    }
    if tx_hash:
        record["txHash"] = tx_hash
    put_item(TableNames.AUDIT_LOG, record)

ETH_ADDRESS_REGEX = re.compile(r"^0x[0-9a-fA-F]{40}$")


def handler(event: dict, context: Any) -> dict:
    """Main Lambda handler for listings operations."""
    try:
        method = event.get("httpMethod", "").upper()
        path = event.get("path", "")

        if method == "POST" and "/buy" in path:
            return handle_buy(event)
        if method == "POST":
            return handle_create_listing(event)
        if method == "GET":
            return handle_get_listings()
        if method == "DELETE":
            return handle_delete_listing(event)

        return error("Method not allowed", 405)
    except Exception as e:
        print(f"Listings error: {e}")
        return error("Internal server error", 500)


def handle_create_listing(event: dict) -> dict:
    """Create a new listing."""
    body_str = event.get("body")
    if not body_str:
        return error("Request body is required", 400)

    try:
        body = json.loads(body_str)
    except json.JSONDecodeError:
        return error("Invalid JSON", 400)

    asset_token = body.get("assetToken", "")
    stablecoin = body.get("stablecoin", "")
    asset_amount = body.get("assetAmount", "")
    price_per_unit = body.get("pricePerUnit", "")

    if not asset_token or not ETH_ADDRESS_REGEX.match(asset_token):
        return error("Invalid assetToken", 400)
    if not stablecoin or not ETH_ADDRESS_REGEX.match(stablecoin):
        return error("Invalid stablecoin", 400)
    if not asset_amount or float(asset_amount) <= 0:
        return error("assetAmount must be positive", 400)
    if not price_per_unit or float(price_per_unit) <= 0:
        return error("pricePerUnit must be positive", 400)

    # Get seller from query param or body
    query_params = event.get("queryStringParameters") or {}
    seller = (query_params.get("seller") or body.get("seller") or "").lower()
    if not seller or not ETH_ADDRESS_REGEX.match(seller):
        return error("seller address required", 400)

    listing = {
        "listingId": str(uuid.uuid4()),
        "seller": seller.lower(),
        "assetToken": asset_token.lower(),
        "assetAmount": asset_amount,
        "stablecoin": stablecoin.lower(),
        "pricePerUnit": price_per_unit,
        "totalPrice": str(float(asset_amount) * float(price_per_unit)),
        "description": body.get("description", ""),
        "status": "ACTIVE",
        "createdAt": int(time.time() * 1000),
    }

    put_item(TableNames.LISTINGS, listing)
    return success(listing, 201)


def handle_get_listings() -> dict:
    """Get all active listings."""
    listings = scan_items(TableNames.LISTINGS)
    active = [l for l in listings if l.get("status") == "ACTIVE"]
    return success({"listings": active})


def handle_delete_listing(event: dict) -> dict:
    """Delete a listing."""
    path_params = event.get("pathParameters") or {}
    listing_id = path_params.get("listingId")
    if not listing_id:
        return error("listingId required", 400)

    delete_item(TableNames.LISTINGS, {"listingId": listing_id})
    return success({"message": "Listing deleted"})


def handle_buy(event: dict) -> dict:
    """Buy a listing - creates trade on-chain and in DynamoDB."""
    body_str = event.get("body")
    if not body_str:
        return error("Request body is required", 400)

    try:
        body = json.loads(body_str)
    except json.JSONDecodeError:
        return error("Invalid JSON", 400)

    listing_id = body.get("listingId")
    buyer = body.get("buyer", "")

    if not listing_id:
        return error("listingId required", 400)
    if not buyer or not ETH_ADDRESS_REGEX.match(buyer):
        return error("buyer address required", 400)

    listing = get_item(TableNames.LISTINGS, {"listingId": listing_id})
    if not listing:
        return error("Listing not found", 404)
    if listing.get("status") != "ACTIVE":
        return error("Listing no longer active", 400)
    if listing.get("seller", "").lower() == buyer.lower():
        return error("Cannot buy your own listing", 400)

    # Generate trade ID (bytes32 format)
    trade_id = "0x" + uuid.uuid4().hex.ljust(64, "0")
    now = int(time.time() * 1000)
    timeout_seconds = 86400  # 24 hours

    # Create trade on-chain first
    try:
        tx_hash, block_number = create_trade_on_chain(
            trade_id=trade_id,
            buyer=buyer.lower(),
            seller=listing["seller"],
            asset_token=listing["assetToken"],
            asset_amount=listing["assetAmount"],
            stablecoin=listing["stablecoin"],
            stablecoin_amount=listing["totalPrice"],
            timeout_seconds=timeout_seconds,
        )
    except Exception as e:
        print(f"Failed to create trade on-chain: {e}")
        return error("Failed to create trade on blockchain", 500)

    trade = {
        "tradeId": trade_id,
        "buyer": buyer.lower(),
        "seller": listing["seller"],
        "assetToken": listing["assetToken"],
        "assetAmount": listing["assetAmount"],
        "stablecoin": listing["stablecoin"],
        "stablecoinAmount": listing["totalPrice"],
        "status": "PENDING",
        "buyerDeposited": False,
        "sellerDeposited": False,
        "createdAt": now,
        "expiresAt": now + timeout_seconds * 1000,
        "txHash": tx_hash,
        "blockNumber": block_number,
    }

    put_item(TableNames.TRADES, trade)

    # Mark listing as sold (conditional write to prevent double-sell)
    from shared.dynamodb import dynamodb
    try:
        table = dynamodb.Table(TableNames.LISTINGS)
        table.update_item(
            Key={"listingId": listing_id},
            UpdateExpression="SET #s = :sold, tradeId = :tid",
            ConditionExpression="#s = :active",
            ExpressionAttributeNames={"#s": "status"},
            ExpressionAttributeValues={":sold": "SOLD", ":active": "ACTIVE", ":tid": trade_id},
        )
    except table.meta.client.exceptions.ConditionalCheckFailedException:
        return error("Listing was already purchased", 409)

    # Log audit event for trade creation
    log_audit(trade_id, "TRADE_CREATED", buyer.lower(), {
        "seller": listing["seller"],
        "assetAmount": listing["assetAmount"],
        "stablecoinAmount": listing["totalPrice"],
        "listingId": listing_id,
    }, tx_hash)

    return success({"trade": trade, "listing": listing}, 201)
