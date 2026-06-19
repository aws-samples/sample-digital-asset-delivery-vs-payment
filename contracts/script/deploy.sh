#!/bin/bash

# ClearSettle Deployment Script for Sepolia Testnet
# This script deploys all smart contracts and saves addresses to deployments.json

set -e  # Exit on error

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo -e "${GREEN}=== ClearSettle Deployment Script ===${NC}\n"

# Check if .env file exists
if [ ! -f .env ]; then
    echo -e "${RED}Error: .env file not found${NC}"
    echo "Please copy .env.example to .env and fill in your values"
    exit 1
fi

# Load environment variables
source .env

# Validate required environment variables
if [ -z "$SEPOLIA_RPC_URL" ]; then
    echo -e "${RED}Error: SEPOLIA_RPC_URL not set in .env${NC}"
    exit 1
fi

if [ -z "$PRIVATE_KEY" ]; then
    echo -e "${RED}Error: PRIVATE_KEY not set in .env${NC}"
    exit 1
fi

echo -e "${GREEN}Step 1: Deploying contracts to Sepolia...${NC}"
forge script script/Deploy.s.sol:Deploy \
    --rpc-url $SEPOLIA_RPC_URL \
    --broadcast \
    --slow \
    -vvv

echo -e "\n${GREEN}Step 2: Deployment complete!${NC}"
echo "Contract addresses have been saved to ../deployments.json"

# Check if Etherscan API key is set for verification
if [ -z "$ETHERSCAN_API_KEY" ]; then
    echo -e "\n${YELLOW}Note: ETHERSCAN_API_KEY not set${NC}"
    echo "Skipping automatic verification. You can verify manually later."
    echo "See script/verify.sh for verification instructions."
else
    echo -e "\n${GREEN}Step 3: Verifying contracts on Etherscan...${NC}"
    echo "This may take a few minutes..."

    # Run verification script
    bash script/verify.sh
fi

echo -e "\n${GREEN}=== Deployment Complete ===${NC}"
echo "Next steps:"
echo "1. Check deployments.json for contract addresses"
echo "2. If not verified, run: bash script/verify.sh"
echo "3. Deploy the AWS backend: bash scripts/deploy.sh --skip-contracts"
