#!/bin/bash

# ClearSettle Contracts Setup Script

set -e

echo "🔧 Setting up ClearSettle smart contracts..."

# Check if Foundry is installed
if ! command -v forge &> /dev/null; then
    echo "❌ Foundry not found. Installing..."
    curl -L https://foundry.paradigm.xyz | bash
    source ~/.bashrc
    foundryup
else
    echo "✅ Foundry is installed"
fi

# Install dependencies
echo "📦 Installing dependencies..."
forge install OpenZeppelin/openzeppelin-contracts@v5.0.0 --no-git
forge install foundry-rs/forge-std --no-git

# Build contracts
echo "🔨 Building contracts..."
forge build

# Run tests
echo "🧪 Running tests..."
forge test -vv

# Generate coverage report
echo "📊 Generating coverage report..."
forge coverage

echo "✅ Setup complete!"
echo ""
echo "Next steps:"
echo "1. Copy .env.example to .env and fill in your values"
echo "2. Run 'forge test' to run tests"
echo "3. Run 'forge script script/Deploy.s.sol' to deploy"
