"""Blockchain helpers for on-chain trade creation"""
import json
import os
from web3 import Web3
from typing import Tuple
from shared.secrets import get_private_key

# ComplianceAllowlist ABI
COMPLIANCE_ALLOWLIST_ABI = [
    {
        "inputs": [{"name": "participant", "type": "address"}],
        "name": "addToAllowlist",
        "outputs": [],
        "stateMutability": "nonpayable",
        "type": "function",
    },
    {
        "inputs": [{"name": "participant", "type": "address"}],
        "name": "removeFromAllowlist",
        "outputs": [],
        "stateMutability": "nonpayable",
        "type": "function",
    },
    {
        "inputs": [{"name": "participant", "type": "address"}],
        "name": "isAllowlisted",
        "outputs": [{"name": "", "type": "bool"}],
        "stateMutability": "view",
        "type": "function",
    },
]

# DvPSettlement ABI (only createTrade function)
DVP_SETTLEMENT_ABI = [
    {
        "inputs": [
            {"name": "tradeId", "type": "bytes32"},
            {"name": "buyer", "type": "address"},
            {"name": "seller", "type": "address"},
            {"name": "assetToken", "type": "address"},
            {"name": "assetAmount", "type": "uint256"},
            {"name": "stablecoin", "type": "address"},
            {"name": "stablecoinAmount", "type": "uint256"},
            {"name": "timeoutSeconds", "type": "uint256"},
        ],
        "name": "createTrade",
        "outputs": [],
        "stateMutability": "nonpayable",
        "type": "function",
    }
]


def create_trade_on_chain(
    trade_id: str,
    buyer: str,
    seller: str,
    asset_token: str,
    asset_amount: str,
    stablecoin: str,
    stablecoin_amount: str,
    timeout_seconds: int = 86400,
) -> Tuple[str, int]:
    """Create a trade on the DvPSettlement contract.

    Returns:
        Tuple of (tx_hash, block_number)
    """
    print(f"[BLOCKCHAIN] create_trade_on_chain called with trade_id={trade_id}")
    print(f"[BLOCKCHAIN] buyer={buyer}, seller={seller}")
    print(f"[BLOCKCHAIN] asset_token={asset_token}, asset_amount={asset_amount}")
    print(f"[BLOCKCHAIN] stablecoin={stablecoin}, stablecoin_amount={stablecoin_amount}")

    rpc_url = os.environ["SEPOLIA_RPC_URL"]
    private_key = get_private_key()
    addresses = json.loads(os.environ["CONTRACT_ADDRESSES"])

    print(f"[BLOCKCHAIN] dvpSettlement={addresses.get('dvpSettlement')}")

    w3 = Web3(Web3.HTTPProvider(rpc_url))
    account = w3.eth.account.from_key(private_key)

    contract = w3.eth.contract(
        address=Web3.to_checksum_address(addresses["dvpSettlement"]),
        abi=DVP_SETTLEMENT_ABI,
    )

    # Convert trade_id to bytes32
    trade_id_bytes = Web3.to_bytes(hexstr=trade_id)

    # Convert amounts (asset token has 18 decimals, stablecoin has 6 decimals for USDC)
    asset_amount_int = int(float(asset_amount) * 1e18)
    stablecoin_amount_int = int(float(stablecoin_amount) * 1e6)

    # Build transaction
    tx = contract.functions.createTrade(
        trade_id_bytes,
        Web3.to_checksum_address(buyer),
        Web3.to_checksum_address(seller),
        Web3.to_checksum_address(asset_token),
        asset_amount_int,
        Web3.to_checksum_address(stablecoin),
        stablecoin_amount_int,
        timeout_seconds,
    ).build_transaction({
        "from": account.address,
        "nonce": w3.eth.get_transaction_count(account.address),
        "gas": 300000,
        "gasPrice": w3.eth.gas_price,
    })

    # Sign and send
    signed_tx = w3.eth.account.sign_transaction(tx, private_key)
    tx_hash = w3.eth.send_raw_transaction(signed_tx.raw_transaction)

    # Wait for receipt
    receipt = w3.eth.wait_for_transaction_receipt(tx_hash)

    result_hash = receipt["transactionHash"].hex()
    result_block = receipt["blockNumber"]
    print(f"[BLOCKCHAIN] Trade created successfully! tx_hash={result_hash}, block={result_block}")

    return result_hash, result_block


def _get_web3_and_account():
    """Return (w3, account, addresses) from env vars."""
    rpc_url = os.environ["SEPOLIA_RPC_URL"]
    private_key = get_private_key()
    addresses = json.loads(os.environ["CONTRACT_ADDRESSES"])
    w3 = Web3(Web3.HTTPProvider(rpc_url))
    account = w3.eth.account.from_key(private_key)
    return w3, account, private_key, addresses


def _send_tx(w3, account, private_key, tx) -> str:
    """Sign, send, wait for receipt and return tx hash."""
    signed = w3.eth.account.sign_transaction(tx, private_key)
    tx_hash = w3.eth.send_raw_transaction(signed.raw_transaction)
    receipt = w3.eth.wait_for_transaction_receipt(tx_hash)
    return receipt["transactionHash"].hex()


def add_to_allowlist(wallet_address: str) -> str:
    """Add a wallet to the on-chain ComplianceAllowlist. Returns tx hash."""
    print(f"[BLOCKCHAIN] add_to_allowlist: {wallet_address}")
    w3, account, private_key, addresses = _get_web3_and_account()

    contract = w3.eth.contract(
        address=Web3.to_checksum_address(addresses["complianceAllowlist"]),
        abi=COMPLIANCE_ALLOWLIST_ABI,
    )

    # Check first to avoid AlreadyAllowlisted revert
    if contract.functions.isAllowlisted(Web3.to_checksum_address(wallet_address)).call():
        print(f"[BLOCKCHAIN] {wallet_address} already allowlisted, skipping")
        return ""

    tx = contract.functions.addToAllowlist(
        Web3.to_checksum_address(wallet_address)
    ).build_transaction({
        "from": account.address,
        "nonce": w3.eth.get_transaction_count(account.address),
        "gas": 100000,
        "gasPrice": w3.eth.gas_price,
    })

    tx_hash = _send_tx(w3, account, private_key, tx)
    print(f"[BLOCKCHAIN] addToAllowlist tx: {tx_hash}")
    return tx_hash


def remove_from_allowlist(wallet_address: str) -> str:
    """Remove a wallet from the on-chain ComplianceAllowlist. Returns tx hash."""
    print(f"[BLOCKCHAIN] remove_from_allowlist: {wallet_address}")
    w3, account, private_key, addresses = _get_web3_and_account()

    contract = w3.eth.contract(
        address=Web3.to_checksum_address(addresses["complianceAllowlist"]),
        abi=COMPLIANCE_ALLOWLIST_ABI,
    )

    # Check first to avoid NotAllowlisted revert
    if not contract.functions.isAllowlisted(Web3.to_checksum_address(wallet_address)).call():
        print(f"[BLOCKCHAIN] {wallet_address} not on allowlist, skipping")
        return ""

    tx = contract.functions.removeFromAllowlist(
        Web3.to_checksum_address(wallet_address)
    ).build_transaction({
        "from": account.address,
        "nonce": w3.eth.get_transaction_count(account.address),
        "gas": 100000,
        "gasPrice": w3.eth.gas_price,
    })

    tx_hash = _send_tx(w3, account, private_key, tx)
    print(f"[BLOCKCHAIN] removeFromAllowlist tx: {tx_hash}")
    return tx_hash
