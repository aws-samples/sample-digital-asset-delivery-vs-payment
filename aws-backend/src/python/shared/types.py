"""Shared types for ClearSettle AWS Backend"""
from enum import Enum
from typing import TypedDict, Optional


class TradeStatus(str, Enum):
    PENDING = "PENDING"
    READY_FOR_SETTLEMENT = "READY_FOR_SETTLEMENT"
    SETTLED = "SETTLED"
    REFUNDED = "REFUNDED"
    EXPIRED = "EXPIRED"


class KYCStatus(str, Enum):
    PENDING = "PENDING"
    APPROVED = "APPROVED"
    REJECTED = "REJECTED"


class ParticipantRole(str, Enum):
    ISSUER = "ISSUER"
    INVESTOR = "INVESTOR"
    ADMIN = "ADMIN"


class Participant(TypedDict, total=False):
    walletAddress: str
    name: str
    email: str
    role: str
    kycStatus: str
    createdAt: int
    updatedAt: int


class Trade(TypedDict, total=False):
    tradeId: str
    buyer: str
    seller: str
    assetToken: str
    assetAmount: str
    stablecoin: str
    stablecoinAmount: str
    status: str
    buyerDeposited: bool
    sellerDeposited: bool
    createdAt: int
    expiresAt: int
    settledAt: Optional[int]
    txHash: Optional[str]


class AuditRecord(TypedDict, total=False):
    tradeId: str
    timestamp: int
    action: str
    actor: str
    txHash: Optional[str]
    blockNumber: Optional[int]
    details: dict
