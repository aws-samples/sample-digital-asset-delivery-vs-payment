# ClearSettle — DvP Settlement Accelerator

> This sample is part of the
> [AWS Digital Asset Samples](https://aws-samples.github.io/aws-digital-asset-samples/)
> collection.

A reference implementation for **Delivery versus Payment (DvP)** settlement of tokenized securities using blockchain and AWS serverless infrastructure. Delivery versus Payment is a securities settlement mechanism where the transfer of assets occurs **if and only if** the corresponding payment occurs simultaneously and atomically. This eliminates settlement risk where one party delivers but the other fails to pay.
Traditional DvP relies on central counterparties, custodians, and T+1/T+2 settlement cycles. This accelerator demonstrates **atomic, real-time T+0 settlement** using smart contracts.

This accelerator is designed as a **POC starter kit** to showcase:
1. **Discovery** — Demo DvP atomic settlement POC to clients in hours
2. **PoC** — Fork and customize for client's asset class
3. **Expand** — Deploy to other EVM chains (Polygon, Avalanche, permissioned networks)

## Target Use Cases

- Tokenized securities (bonds, equities, real estate)
- Private equity fund subscriptions
- Repo and securities lending
- Cross-border settlement
- Carbon credit trading

## Key Features

- **Atomic Settlement** — Both asset and payment transfer in a single transaction, or neither
- **Escrow-based Flow** — Buyer deposits USDC, seller deposits tokens, admin triggers settlement
- **KYC/Compliance** — On-chain allowlist gates who can participate in trades
- **Settlement Readiness Checks** — Admins can pre-check trade readiness before submitting settlement transactions
- **Timeout & Refunds** — Expired trades automatically refundable to protect participants
- **Audit Trail** — All trade lifecycle events logged to DynamoDB
- **Cognito Authentication** — Secure API access

## Trade Flow

1. **Seller** lists asset tokens for sale (creates listing)
2. **Buyer** purchases listing → trade created on-chain
3. **Buyer** approves USDC → deposits into DVP escrow
4. **Seller** approves tokens → deposits into DVP escrow
5. **Admin** triggers settlement → atomic swap executes
6. Buyer receives tokens, seller receives USDC

## AWS Services Used

| Service | Purpose |
|---------|---------|
| Amazon API Gateway | REST API endpoint |
| AWS Lambda | Trade processing, participant management |
| Amazon DynamoDB | Trades, participants, audit logs |
| Amazon Cognito | User authentication |
| Amazon SNS | Notifications |
| Amazon EventBridge | Event routing |

## Quick Start

### Prerequisites

- AWS CLI configured with appropriate permissions
- AWS SAM CLI (`brew install aws-sam-cli`)
- Foundry (`curl -L https://foundry.paradigm.xyz | bash && foundryup`)
- Python 3.13
- `jq` (`brew install jq`)
- A Sepolia wallet with testnet ETH for gas (get from a faucet)

### 1. Configure contracts

```bash
cd contracts

# Install Solidity dependencies (forge-std and OpenZeppelin)
forge install foundry-rs/forge-std OpenZeppelin/openzeppelin-contracts

# Copy and fill in environment variables
cp .env.example .env
# Edit .env: set PRIVATE_KEY, and optionally ETHERSCAN_API_KEY
# SEPOLIA_RPC_URL defaults to a free public endpoint — no API key needed

# Run tests to verify everything compiles and passes
forge test
```

### 2. Deploy everything (contracts + AWS backend)

```bash
# From repo root — deploys contracts to Sepolia, then builds and deploys the SAM backend
bash scripts/deploy.sh
```

This script:
1. Deploys all four contracts to Sepolia and writes their addresses to `deployments.json`
2. Builds the Lambda layer and functions via `sam build`
3. Deploys the CloudFormation stack (`clearsettle-dev` by default), injecting the RPC URL, private key, and each contract address directly into Lambda environment variables

To use a different stack name: `bash scripts/deploy.sh --stack-name my-stack`

To redeploy only the AWS backend (contracts already deployed): `bash scripts/deploy.sh --skip-contracts`

### 3. Configure & run the frontend

```bash
# Writes frontend/.env.local from CloudFormation outputs and deployments.json
bash scripts/setup-frontend-env.sh

cd frontend
npm install
npm run dev
```

### 4. Create the demo user

```bash
bash scripts/create-demo-user.sh
```

This creates a single `demo` user (password: `DemoPass123!`) that can act as buyer, seller, and admin. The script also verifies the login works and prints a snippet for getting a token.

### 5. Run the demo

Open `http://localhost:3000` and sign in with `demo` / `DemoPass123!`.

**Step 1 — Admin: onboard participants**
- Go to the **Admin** tab
- Add two participants: one with role `ISSUER` (seller's wallet address) and one with role `INVESTOR` (buyer's wallet address)
- Click **Approve** for each — this registers them on the on-chain allowlist

**Step 2 — Seller: get tokens and create a listing**
- Go to the **Seller** tab
- Use **Get Test Tokens** to mint TokenizedAsset to the seller's wallet
- Fill in **List for Sale**: enter an amount, price per token, and description, then submit

**Step 3 — Buyer: get USDC and purchase the listing**
- Go to the **Buyer** tab
- Use **Get Test USDC** to mint mock USDC to the buyer's wallet
- In **Marketplace**, click **Buy** on the listing — this creates the trade on-chain

**Step 4 — Buyer: deposit USDC into escrow**
- Still on the **Buyer** tab, find the trade under **Available Trades**
- Click **Approve USDC**, then **Deposit USDC** — funds move into the DVP escrow contract

**Step 5 — Seller: deposit tokens into escrow**
- Go to the **Seller** tab → **Pending Trades**
- Click **Approve**, then **Deposit** — tokens move into the DVP escrow contract

**Step 6 — Admin: settle**
- Go to the **Admin** tab → **Trade Monitor**
- Click **Settle Now** — the app checks settlement readiness, then a single on-chain transaction atomically transfers USDC to the seller and tokens to the buyer

The **Audit Trail** section on the Admin tab logs every step.

## License
This library is licensed under the MIT-0 License. See the LICENSE file.

## Security
See CONTRIBUTING for more information.

## Contributors
- Bala KP
- Arun Selvaraj
- Simon Goldberg
