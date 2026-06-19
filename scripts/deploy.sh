#!/bin/bash
# ClearSettle Full-Stack Deployment Script
# Deploys smart contracts to Sepolia, then deploys the AWS SAM backend.
#
# Usage:
#   bash scripts/deploy.sh [--stack-name <name>] [--skip-contracts]
#
# Options:
#   --stack-name    CloudFormation stack name (default: clearsettle-dev)
#   --skip-contracts  Skip contract deployment (use existing deployments.json)

set -e

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STACK_NAME="clearsettle-dev"
SKIP_CONTRACTS=false

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m'

# Parse args
while [[ $# -gt 0 ]]; do
  case $1 in
    --stack-name) STACK_NAME="$2"; shift 2 ;;
    --skip-contracts) SKIP_CONTRACTS=true; shift ;;
    *) echo -e "${RED}Unknown option: $1${NC}"; exit 1 ;;
  esac
done

echo -e "${BLUE}============================================${NC}"
echo -e "${BLUE}   ClearSettle Full-Stack Deployment${NC}"
echo -e "${BLUE}   Stack: ${STACK_NAME}${NC}"
echo -e "${BLUE}============================================${NC}\n"

# ── Prerequisite checks ──────────────────────────────────────────────────────
echo -e "${GREEN}Checking prerequisites...${NC}"
for cmd in forge cast sam aws jq; do
  if ! command -v "$cmd" &>/dev/null; then
    echo -e "${RED}Error: '$cmd' is not installed or not in PATH${NC}"
    case $cmd in
      forge|cast) echo "  Install Foundry: curl -L https://foundry.paradigm.xyz | bash && foundryup" ;;
      sam)        echo "  Install SAM CLI: brew install aws-sam-cli" ;;
      aws)        echo "  Install AWS CLI: https://aws.amazon.com/cli/" ;;
      jq)         echo "  Install jq: brew install jq" ;;
    esac
    exit 1
  fi
done
echo "  All prerequisites found."

# ── Load contracts/.env ───────────────────────────────────────────────────────
ENV_FILE="$REPO_ROOT/contracts/.env"
if [ ! -f "$ENV_FILE" ]; then
  echo -e "${RED}Error: contracts/.env not found${NC}"
  echo "  Copy and fill in: cp contracts/.env.example contracts/.env"
  exit 1
fi
source "$ENV_FILE"

if [ -z "$SEPOLIA_RPC_URL" ]; then
  echo -e "${RED}Error: SEPOLIA_RPC_URL not set in contracts/.env${NC}"; exit 1
fi
if [ -z "$PRIVATE_KEY" ]; then
  echo -e "${RED}Error: PRIVATE_KEY not set in contracts/.env${NC}"; exit 1
fi
echo "  contracts/.env loaded."

# ── Step 1: Deploy smart contracts ───────────────────────────────────────────
if [ "$SKIP_CONTRACTS" = false ]; then
  echo -e "\n${GREEN}Step 1: Deploying smart contracts to Sepolia...${NC}"
  cd "$REPO_ROOT/contracts"
  bash script/deploy.sh
  cd "$REPO_ROOT"
  echo -e "  Contracts deployed."
else
  echo -e "\n${YELLOW}Step 1: Skipping contract deployment (--skip-contracts)${NC}"
fi

# ── Read deployments.json ─────────────────────────────────────────────────────
DEPLOYMENTS_FILE="$REPO_ROOT/contracts/deployments.json"
if [ ! -f "$DEPLOYMENTS_FILE" ]; then
  echo -e "${RED}Error: deployments.json not found at repo root${NC}"
  echo "  Run without --skip-contracts or deploy contracts manually first."
  exit 1
fi

DVP_ADDR=$(jq -r '.DvPSettlement' "$DEPLOYMENTS_FILE")
ASSET_ADDR=$(jq -r '.TokenizedAsset' "$DEPLOYMENTS_FILE")
USDC_ADDR=$(jq -r '.MockUSDC' "$DEPLOYMENTS_FILE")
ALLOWLIST_ADDR=$(jq -r '.ComplianceAllowlist' "$DEPLOYMENTS_FILE")

for var in DVP_ADDR ASSET_ADDR USDC_ADDR ALLOWLIST_ADDR; do
  val="${!var}"
  if [ -z "$val" ] || [ "$val" = "null" ]; then
    echo -e "${RED}Error: Could not read $var from deployments.json${NC}"; exit 1
  fi
done

echo -e "\n  Contract addresses:"
echo "    DvPSettlement:      $DVP_ADDR"
echo "    TokenizedAsset:     $ASSET_ADDR"
echo "    MockUSDC:           $USDC_ADDR"
echo "    ComplianceAllowlist:$ALLOWLIST_ADDR"

# ── Step 2: SAM build ─────────────────────────────────────────────────────────
echo -e "\n${GREEN}Step 2: Building Lambda functions (sam build)...${NC}"
cd "$REPO_ROOT/aws-backend"
sam build
cd "$REPO_ROOT"
echo "  SAM build complete."

# ── Step 3: Store private key in Secrets Manager ──────────────────────────────
echo -e "\n${GREEN}Step 3: Storing private key in Secrets Manager...${NC}"
AWS_REGION=$(aws configure get region 2>/dev/null || echo "us-east-1")
SECRET_NAME="clearsettle/${STACK_NAME}/deployer-private-key"

# Create or update the secret
if aws secretsmanager describe-secret --secret-id "$SECRET_NAME" --region "$AWS_REGION" &>/dev/null; then
  aws secretsmanager put-secret-value \
    --secret-id "$SECRET_NAME" \
    --secret-string "{\"PRIVATE_KEY\":\"$PRIVATE_KEY\"}" \
    --region "$AWS_REGION" >/dev/null
  echo "  Secret updated."
else
  aws secretsmanager create-secret \
    --name "$SECRET_NAME" \
    --description "Ethereum deployer private key for ${STACK_NAME}" \
    --secret-string "{\"PRIVATE_KEY\":\"$PRIVATE_KEY\"}" \
    --region "$AWS_REGION" >/dev/null
  echo "  Secret created."
fi

SECRET_ARN=$(aws secretsmanager describe-secret \
  --secret-id "$SECRET_NAME" \
  --region "$AWS_REGION" \
  --query 'ARN' --output text)
echo "  ARN: $SECRET_ARN"

# ── Step 4: SAM deploy ────────────────────────────────────────────────────────
echo -e "\n${GREEN}Step 4: Deploying AWS backend (sam deploy)...${NC}"
echo "  Stack name: $STACK_NAME"
echo "  This may take several minutes on first deploy...\n"

cd "$REPO_ROOT/aws-backend"
sam deploy \
  --stack-name "$STACK_NAME" \
  --region "$AWS_REGION" \
  --resolve-s3 \
  --capabilities CAPABILITY_IAM \
  --no-confirm-changeset \
  --parameter-overrides \
    SepoliaRpcUrl="$SEPOLIA_RPC_URL" \
    PrivateKeySecretArn="$SECRET_ARN" \
    DvpSettlementAddress="$DVP_ADDR" \
    TokenizedAssetAddress="$ASSET_ADDR" \
    MockUSDCAddress="$USDC_ADDR" \
    ComplianceAllowlistAddress="$ALLOWLIST_ADDR"
cd "$REPO_ROOT"

# ── Print stack outputs ───────────────────────────────────────────────────────
echo -e "\n${GREEN}Step 5: Stack outputs${NC}"
aws cloudformation describe-stacks \
  --stack-name "$STACK_NAME" \
  --region "$AWS_REGION" \
  --query "Stacks[0].Outputs[*].[OutputKey,OutputValue]" \
  --output table 2>/dev/null || echo "  (Could not fetch stack outputs)"

echo -e "\n${GREEN}============================================${NC}"
echo -e "${GREEN}   Deployment complete!${NC}"
echo -e "${GREEN}============================================${NC}"
echo ""
echo "Next steps:"
echo "  1. Set up frontend environment:"
echo "     bash scripts/setup-frontend-env.sh $STACK_NAME"
echo "  2. Start the frontend:"
echo "     cd frontend && npm install && npm run dev"
