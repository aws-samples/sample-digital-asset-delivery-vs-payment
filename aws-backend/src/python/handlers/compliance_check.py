"""Compliance check Lambda handler"""
import json
import re

from shared.dynamodb import get_item, TableNames
from shared.response import success, error
from shared.types import KYCStatus

ETH_ADDRESS_REGEX = re.compile(r"^0x[0-9a-fA-F]{40}$")


def validate_request(body: dict) -> str | None:
    if not body.get("buyer") or not ETH_ADDRESS_REGEX.match(body["buyer"]):
        return "Invalid buyer address"
    if not body.get("seller") or not ETH_ADDRESS_REGEX.match(body["seller"]):
        return "Invalid seller address"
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
        
        buyer_address = body["buyer"].lower()
        seller_address = body["seller"].lower()
        
        # Query DynamoDB for buyer and seller
        buyer_record = get_item(TableNames.PARTICIPANTS, {"walletAddress": buyer_address})
        seller_record = get_item(TableNames.PARTICIPANTS, {"walletAddress": seller_address})
        
        if not buyer_record:
            return success({"approved": False, "reason": "Buyer not found in participants registry"})
        
        if not seller_record:
            return success({"approved": False, "reason": "Seller not found in participants registry"})
        
        if buyer_record.get("kycStatus") != KYCStatus.APPROVED.value:
            return success({
                "approved": False,
                "reason": f"Buyer KYC status is {buyer_record.get('kycStatus')}, expected APPROVED",
            })
        
        if seller_record.get("kycStatus") != KYCStatus.APPROVED.value:
            return success({
                "approved": False,
                "reason": f"Seller KYC status is {seller_record.get('kycStatus')}, expected APPROVED",
            })
        
        return success({"approved": True})
    
    except Exception as e:
        print(f"ComplianceCheck error: {e}")
        return error("Internal server error", 500)
