"""Participant management Lambda handler"""
import json
import re
import time

from shared.dynamodb import put_item, get_item, update_item, scan_items, delete_item, TableNames
from shared.response import success, error
from shared.types import KYCStatus, ParticipantRole
from shared.blockchain import add_to_allowlist, remove_from_allowlist

ETH_ADDRESS_REGEX = re.compile(r"^0x[0-9a-fA-F]{40}$")
VALID_ROLES = [ParticipantRole.ISSUER.value, ParticipantRole.INVESTOR.value]


def validate_create_request(body: dict) -> str | None:
    if not body.get("walletAddress") or not ETH_ADDRESS_REGEX.match(body["walletAddress"]):
        return "Invalid walletAddress: must be a valid Ethereum address"
    if not body.get("name") or not isinstance(body["name"], str) or not body["name"].strip():
        return "name is required and must be a non-empty string"
    if not body.get("role") or body["role"].upper() not in VALID_ROLES:
        return f"role must be one of: {', '.join(VALID_ROLES)}"
    return None


def handler(event, context):
    try:
        method = event.get("httpMethod", "").upper()
        path = event.get("resource") or event.get("path") or ""
        
        if method == "POST":
            return handle_create_participant(event)
        
        if method == "PUT" and "/approve" in path:
            return handle_approve_participant(event)
        
        if method == "PUT":
            return handle_update_participant(event)
        
        if method == "GET":
            return handle_get_participants()
        
        if method == "DELETE":
            return handle_delete_participant(event)
        
        return error("Method not allowed", 405)
    
    except Exception as e:
        print(f"ParticipantManagement error: {e}")
        return error("Internal server error", 500)


def handle_create_participant(event):
    if not event.get("body"):
        return error("Request body is required", 400)
    
    try:
        body = json.loads(event["body"])
    except json.JSONDecodeError:
        return error("Invalid JSON in request body", 400)
    
    validation_error = validate_create_request(body)
    if validation_error:
        return error(validation_error, 400)
    
    wallet_address = body["walletAddress"].lower()
    
    # Check if participant already exists
    existing = get_item(TableNames.PARTICIPANTS, {"walletAddress": wallet_address})
    if existing:
        return error("Participant with this wallet address already exists", 409)
    
    now = int(time.time() * 1000)
    participant = {
        "walletAddress": wallet_address,
        "name": body["name"].strip(),
        "role": body["role"].upper(),
        "kycStatus": KYCStatus.PENDING.value,
        "email": body.get("email", ""),
        "createdAt": now,
        "updatedAt": now,
    }
    
    put_item(TableNames.PARTICIPANTS, participant)
    
    return success(participant, 201)


def handle_approve_participant(event):
    participant_id = (event.get("pathParameters") or {}).get("participantId")
    
    if not participant_id:
        return error("participantId path parameter is required", 400)
    
    wallet_address = participant_id.lower()
    
    existing = get_item(TableNames.PARTICIPANTS, {"walletAddress": wallet_address})
    if not existing:
        return error("Participant not found", 404)
    
    if existing.get("kycStatus") == KYCStatus.APPROVED.value:
        return success(existing)
    
    updated = update_item(
        TableNames.PARTICIPANTS,
        {"walletAddress": wallet_address},
        "SET kycStatus = :status, updatedAt = :now",
        {
            ":status": KYCStatus.APPROVED.value,
            ":now": int(time.time() * 1000),
        },
    )

    try:
        tx_hash = add_to_allowlist(wallet_address)
        if tx_hash:
            updated["allowlistTxHash"] = tx_hash
    except Exception as e:
        print(f"[WARNING] Failed to add {wallet_address} to on-chain allowlist: {e}")

    return success(updated)


def handle_update_participant(event):
    participant_id = (event.get("pathParameters") or {}).get("participantId")
    
    if not participant_id:
        return error("participantId path parameter is required", 400)
    
    wallet_address = participant_id.lower()
    
    existing = get_item(TableNames.PARTICIPANTS, {"walletAddress": wallet_address})
    if not existing:
        return error("Participant not found", 404)
    
    if not event.get("body"):
        return error("Request body is required", 400)
    
    try:
        body = json.loads(event["body"])
    except json.JSONDecodeError:
        return error("Invalid JSON in request body", 400)
    
    update_expr_parts = ["updatedAt = :now"]
    expr_values = {":now": int(time.time() * 1000)}
    
    if body.get("name"):
        update_expr_parts.append("name = :name")
        expr_values[":name"] = body["name"].strip()
    
    if body.get("role") and body["role"].upper() in VALID_ROLES:
        update_expr_parts.append("role = :role")
        expr_values[":role"] = body["role"].upper()
    
    updated = update_item(
        TableNames.PARTICIPANTS,
        {"walletAddress": wallet_address},
        "SET " + ", ".join(update_expr_parts),
        expr_values,
    )
    
    return success(updated)


def handle_get_participants():
    participants = scan_items(TableNames.PARTICIPANTS)
    return success({"participants": participants})


def handle_delete_participant(event):
    participant_id = (event.get("pathParameters") or {}).get("participantId")
    
    if not participant_id:
        return error("participantId path parameter is required", 400)
    
    wallet_address = participant_id.lower()
    
    existing = get_item(TableNames.PARTICIPANTS, {"walletAddress": wallet_address})
    if not existing:
        return error("Participant not found", 404)
    
    delete_item(TableNames.PARTICIPANTS, {"walletAddress": wallet_address})

    try:
        remove_from_allowlist(wallet_address)
    except Exception as e:
        print(f"[WARNING] Failed to remove {wallet_address} from on-chain allowlist: {e}")

    return success({"message": "Participant deleted", "walletAddress": wallet_address})
