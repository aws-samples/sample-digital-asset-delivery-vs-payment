"""Get trades Lambda handler"""
import json
import time

from shared.dynamodb import query_items, get_item, update_item, put_item, TableNames
from shared.response import success, error
from shared.types import TradeStatus
from boto3.dynamodb.conditions import Key

# Valid state transitions: current_status -> set of allowed next statuses
VALID_TRANSITIONS = {
    TradeStatus.PENDING.value: {TradeStatus.READY_FOR_SETTLEMENT.value, TradeStatus.EXPIRED.value},
    TradeStatus.READY_FOR_SETTLEMENT.value: {TradeStatus.SETTLED.value, TradeStatus.EXPIRED.value},
}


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


def handler(event, context):
    try:
        method = event.get("httpMethod", "").upper()
        trade_id = (event.get("pathParameters") or {}).get("tradeId")
        
        if method == "PUT" and trade_id:
            return handle_update_trade(trade_id, event)
        
        if trade_id:
            return handle_get_by_id(trade_id)
        
        return handle_get_with_filters(event)
    
    except Exception as e:
        print(f"GetTrades error: {e}")
        return error("Internal server error", 500)


def handle_get_by_id(trade_id: str):
    trade = get_item(TableNames.TRADES, {"tradeId": trade_id})
    
    if not trade:
        return error("Trade not found", 404)
    
    return success(trade)


def handle_get_with_filters(event):
    params = event.get("queryStringParameters") or {}
    
    if params.get("status"):
        return query_by_status(params["status"], params.get("startDate"), params.get("endDate"))
    
    if params.get("buyer"):
        return query_by_buyer(params["buyer"], params.get("startDate"), params.get("endDate"))
    
    if params.get("seller"):
        return query_by_seller(params["seller"], params.get("startDate"), params.get("endDate"))
    
    # No filter - query all statuses
    statuses = ["PENDING", "READY_FOR_SETTLEMENT", "SETTLED", "REFUNDED", "EXPIRED"]
    all_trades = []
    
    for status in statuses:
        trades = query_by_status_internal(status)
        all_trades.extend(trades)
    
    # Sort by createdAt descending
    all_trades.sort(key=lambda t: t.get("createdAt", 0), reverse=True)
    
    return success({"trades": all_trades})


def query_by_status_internal(status: str) -> list:
    from shared.dynamodb import dynamodb
    table = dynamodb.Table(TableNames.TRADES)
    
    response = table.query(
        IndexName="StatusIndex",
        KeyConditionExpression=Key("status").eq(status),
    )
    return response.get("Items", [])


def query_by_status(status: str, start_date: str = None, end_date: str = None):
    from shared.dynamodb import dynamodb
    table = dynamodb.Table(TableNames.TRADES)
    
    key_condition = Key("status").eq(status)
    
    if start_date and end_date:
        key_condition = key_condition & Key("createdAt").between(int(start_date), int(end_date))
    elif start_date:
        key_condition = key_condition & Key("createdAt").gte(int(start_date))
    elif end_date:
        key_condition = key_condition & Key("createdAt").lte(int(end_date))
    
    response = table.query(
        IndexName="StatusIndex",
        KeyConditionExpression=key_condition,
    )
    
    return success({"trades": response.get("Items", [])})


def query_by_buyer(buyer: str, start_date: str = None, end_date: str = None):
    from shared.dynamodb import dynamodb
    table = dynamodb.Table(TableNames.TRADES)
    
    key_condition = Key("buyer").eq(buyer.lower())
    
    if start_date and end_date:
        key_condition = key_condition & Key("createdAt").between(int(start_date), int(end_date))
    elif start_date:
        key_condition = key_condition & Key("createdAt").gte(int(start_date))
    elif end_date:
        key_condition = key_condition & Key("createdAt").lte(int(end_date))
    
    response = table.query(
        IndexName="BuyerIndex",
        KeyConditionExpression=key_condition,
    )
    
    return success({"trades": response.get("Items", [])})


def query_by_seller(seller: str, start_date: str = None, end_date: str = None):
    from shared.dynamodb import dynamodb
    table = dynamodb.Table(TableNames.TRADES)
    
    key_condition = Key("seller").eq(seller.lower())
    
    if start_date and end_date:
        key_condition = key_condition & Key("createdAt").between(int(start_date), int(end_date))
    elif start_date:
        key_condition = key_condition & Key("createdAt").gte(int(start_date))
    elif end_date:
        key_condition = key_condition & Key("createdAt").lte(int(end_date))
    
    response = table.query(
        IndexName="SellerIndex",
        KeyConditionExpression=key_condition,
    )
    
    return success({"trades": response.get("Items", [])})


def handle_update_trade(trade_id: str, event):
    if not event.get("body"):
        return error("Request body required", 400)
    
    body = json.loads(event["body"])
    
    # Get current trade to check deposit status
    current_trade = get_item(TableNames.TRADES, {"tradeId": trade_id})
    if not current_trade:
        return error("Trade not found", 404)
    
    updates = []
    expr_values = {}
    expr_names = {}
    
    # Track deposit states
    buyer_deposited = current_trade.get("buyerDeposited", False)
    seller_deposited = current_trade.get("sellerDeposited", False)
    
    if "status" in body:
        new_status = body["status"]
        current_status = current_trade.get("status")
        allowed = VALID_TRANSITIONS.get(current_status, set())
        if new_status not in allowed:
            return error(f"Cannot transition from {current_status} to {new_status}", 400)
        updates.append("#s = :status")
        expr_values[":status"] = new_status
        expr_names["#s"] = "status"
    
    if "buyerDeposited" in body:
        updates.append("buyerDeposited = :bd")
        expr_values[":bd"] = body["buyerDeposited"]
        buyer_deposited = body["buyerDeposited"]
    
    if "sellerDeposited" in body:
        updates.append("sellerDeposited = :sd")
        expr_values[":sd"] = body["sellerDeposited"]
        seller_deposited = body["sellerDeposited"]
    
    if "txHash" in body:
        updates.append("txHash = :tx")
        expr_values[":tx"] = body["txHash"]
    
    # Auto-update status to READY_FOR_SETTLEMENT if both deposits complete
    if buyer_deposited and seller_deposited and current_trade.get("status") == "PENDING":
        updates.append("#s = :status")
        expr_values[":status"] = "READY_FOR_SETTLEMENT"
        expr_names["#s"] = "status"
    
    if not updates:
        return error("No fields to update", 400)
    
    result = update_item(
        TableNames.TRADES,
        {"tradeId": trade_id},
        "SET " + ", ".join(updates),
        expr_values,
        expr_names if expr_names else None,
    )
    
    # Log audit events
    tx_hash = body.get("txHash")
    if "buyerDeposited" in body and body["buyerDeposited"]:
        log_audit(trade_id, "BUYER_DEPOSITED", current_trade.get("buyer", "UNKNOWN"), 
                  {"amount": current_trade.get("stablecoinAmount")}, tx_hash)
    
    if "sellerDeposited" in body and body["sellerDeposited"]:
        log_audit(trade_id, "SELLER_DEPOSITED", current_trade.get("seller", "UNKNOWN"),
                  {"amount": current_trade.get("assetAmount")}, tx_hash)
    
    if "status" in body and body["status"] == "SETTLED":
        log_audit(trade_id, "SETTLED", "ADMIN", 
                  {"buyer": current_trade.get("buyer"), "seller": current_trade.get("seller")}, tx_hash)
    
    return success(result)
