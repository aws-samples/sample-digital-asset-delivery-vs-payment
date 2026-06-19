#!/bin/bash

# ClearSettle Contract Verification Script for Etherscan
# This script verifies all deployed contracts on Etherscan

set -e  # Exit on error

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo -e "${GREEN}=== ClearSettle Contract Verification ===${NC}\n"

# Check if .env file exists
if [ ! -f .env ]; then
    echo -e "${RED}Error: .env file not found${NC}"
    exit 1
fi

# Load environment variables
source .env

# Check if deployments.json exists
if [ ! -f deployments.json ]; then
    echo -e "${RED}Error: deployments.json not found${NC}"
    echo "Please run deployment script first: bash script/deploy.sh"
    exit 1
fi

# Validate Etherscan API key
if [ -z "$ETHERSCAN_API_KEY" ]; then
    echo -e "${RED}Error: ETHERSCAN_API_KEY not set in .env${NC}"
    exit 1
fi

# Validate private key (needed to derive deployer address)
if [ -z "$PRIVATE_KEY" ]; then
    echo -e "${RED}Error: PRIVATE_KEY not set in .env${NC}"
    exit 1
fi

# Derive deployer address from private key
DEPLOYER_ADDRESS=$(cast wallet address --private-key $PRIVATE_KEY)
echo "Deployer address: $DEPLOYER_ADDRESS"

# Parse contract addresses from deployments.json
ALLOWLIST_ADDRESS=$(jq -r '.ComplianceAllowlist' deployments.json)
USDC_ADDRESS=$(jq -r '.MockUSDC' deployments.json)
TOKEN_ADDRESS=$(jq -r '.TokenizedAsset' deployments.json)
DVP_ADDRESS=$(jq -r '.DvPSettlement' deployments.json)

echo "Contract addresses loaded from deployments.json:"
echo "  ComplianceAllowlist: $ALLOWLIST_ADDRESS"
echo "  MockUSDC: $USDC_ADDRESS"
echo "  TokenizedAsset: $TOKEN_ADDRESS"
echo "  DvPSettlement: $DVP_ADDRESS"
echo ""

# Verify ComplianceAllowlist (no constructor args)
echo -e "${GREEN}Verifying ComplianceAllowlist...${NC}"
forge verify-contract \
    --chain-id 11155111 \
    --etherscan-api-key $ETHERSCAN_API_KEY \
    --watch \
    $ALLOWLIST_ADDRESS \
    src/ComplianceAllowlist.sol:ComplianceAllowlist \
    || echo -e "${YELLOW}ComplianceAllowlist verification failed or already verified${NC}"

# Verify MockUSDC (no constructor args)
echo -e "\n${GREEN}Verifying MockUSDC...${NC}"
forge verify-contract \
    --chain-id 11155111 \
    --etherscan-api-key $ETHERSCAN_API_KEY \
    --watch \
    $USDC_ADDRESS \
    src/MockUSDC.sol:MockUSDC \
    || echo -e "${YELLOW}MockUSDC verification failed or already verified${NC}"

# Verify TokenizedAsset (constructor args: name, symbol, allowlist, issuer)
echo -e "\n${GREEN}Verifying TokenizedAsset...${NC}"
forge verify-contract \
    --chain-id 11155111 \
    --etherscan-api-key $ETHERSCAN_API_KEY \
    --watch \
    --constructor-args $(cast abi-encode "constructor(string,string,address,address)" "Tokenized Bond" "TBOND" $ALLOWLIST_ADDRESS $DEPLOYER_ADDRESS) \
    $TOKEN_ADDRESS \
    src/TokenizedAsset.sol:TokenizedAsset \
    || echo -e "${YELLOW}TokenizedAsset verification failed or already verified${NC}"

# Verify DvPSettlement (constructor args: allowlist, admin)
echo -e "\n${GREEN}Verifying DvPSettlement...${NC}"
forge verify-contract \
    --chain-id 11155111 \
    --etherscan-api-key $ETHERSCAN_API_KEY \
    --watch \
    --constructor-args $(cast abi-encode "constructor(address,address)" $ALLOWLIST_ADDRESS $DEPLOYER_ADDRESS) \
    $DVP_ADDRESS \
    src/DvPSettlement.sol:DvPSettlement \
    || echo -e "${YELLOW}DvPSettlement verification failed or already verified${NC}"

echo -e "\n${GREEN}=== Verification Complete ===${NC}"
echo "Check Etherscan for verification status:"
echo "  ComplianceAllowlist: https://sepolia.etherscan.io/address/$ALLOWLIST_ADDRESS#code"
echo "  MockUSDC: https://sepolia.etherscan.io/address/$USDC_ADDRESS#code"
echo "  TokenizedAsset: https://sepolia.etherscan.io/address/$TOKEN_ADDRESS#code"
echo "  DvPSettlement: https://sepolia.etherscan.io/address/$DVP_ADDRESS#code"
