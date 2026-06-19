#!/bin/bash
# ClearSettle Backup Script
# Creates a timestamped backup of all configuration and data

set -e

TIMESTAMP=$(date +%Y%m%d_%H%M%S)
BACKUP_DIR="backup/${TIMESTAMP}"

echo "Creating backup in ${BACKUP_DIR}..."
mkdir -p "${BACKUP_DIR}"

# 1. Export DynamoDB tables
echo "Exporting DynamoDB tables..."
aws dynamodb scan --table-name ClearSettle-Participants > "${BACKUP_DIR}/participants.json" 2>/dev/null || echo "Warning: Could not export Participants"
aws dynamodb scan --table-name ClearSettle-Trades > "${BACKUP_DIR}/trades.json" 2>/dev/null || echo "Warning: Could not export Trades"
aws dynamodb scan --table-name ClearSettle-AuditLog > "${BACKUP_DIR}/audit-log.json" 2>/dev/null || echo "Warning: Could not export AuditLog"
aws dynamodb scan --table-name ClearSettle-Listings > "${BACKUP_DIR}/listings.json" 2>/dev/null || echo "Warning: Could not export Listings"

# 3. Copy contract environment
echo "Backing up contract config..."
cp contracts/.env "${BACKUP_DIR}/contracts.env" 2>/dev/null || echo "Warning: No contracts/.env found"

# 4. Export CloudFormation stack
echo "Exporting CloudFormation stack..."
aws cloudformation describe-stacks --stack-name clearsettle-backend > "${BACKUP_DIR}/cloudformation-stack.json" 2>/dev/null || echo "Warning: Could not export stack"

# 5. Save frontend config
echo "Backing up frontend config..."
cp frontend/.env.local "${BACKUP_DIR}/frontend.env.local" 2>/dev/null || echo "Warning: No frontend/.env.local found"
cp frontend/src/config/contracts.ts "${BACKUP_DIR}/contracts-config.ts" 2>/dev/null || echo "Warning: No contracts config found"

# 6. Create summary
echo "Creating backup summary..."
cat > "${BACKUP_DIR}/README.txt" << EOF
ClearSettle Backup - ${TIMESTAMP}

Contract Addresses:
- DVP Settlement: 0xE35cA72309eC3737d614185Fa19a10cE00F3Cba0
- Tokenized Asset: 0x5E9ba110c8bA494082037EC67007C6A6fB2976E1
- Mock USDC: 0xFa4b15485fFbB8E9e6E0616c9a5517888287068F
- Compliance Allowlist: 0x9444cF6C57f817A3eBc64a337AFA04a8cc789F7e

Files included:
- participants.json: Participant registry
- trades.json: Trade records
- audit-log.json: Audit trail
- listings.json: Marketplace listings
- contracts.env: Contract deployment config
- frontend.env: Frontend environment
- contracts-config.ts: Frontend contract addresses
- cloudformation-stack.json: AWS infrastructure

To restore DynamoDB data, use aws dynamodb batch-write-item
EOF

echo ""
echo "Backup complete: ${BACKUP_DIR}"
echo "Files created:"
ls -la "${BACKUP_DIR}"
