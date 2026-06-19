#!/bin/bash
# ClearSettle Demo User Setup
# Creates a single demo user for testing all roles (buyer, seller, admin)
#
# Usage:
#   bash scripts/create-demo-user.sh [<stack-name>]
#
# Arguments:
#   stack-name  CloudFormation stack name (default: clearsettle-dev)

set -e

STACK_NAME="${1:-clearsettle-dev}"
DEMO_USERNAME="demo"
DEMO_PASSWORD="DemoPass123!"

GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

AWS_REGION=$(aws configure get region 2>/dev/null || echo "us-east-1")

# Get User Pool ID and Client ID from stack outputs
echo "Fetching Cognito IDs from stack: $STACK_NAME..."

STACK_JSON=$(aws cloudformation describe-stacks \
  --stack-name "$STACK_NAME" \
  --region "$AWS_REGION" \
  --query "Stacks[0].Outputs" \
  --output json 2>/dev/null) || {
  echo -e "${RED}Error: Could not describe stack '$STACK_NAME'${NC}"
  echo "  Make sure the stack is deployed: bash scripts/deploy.sh"
  exit 1
}

USER_POOL_ID=$(echo "$STACK_JSON" | jq -r '.[] | select(.OutputKey == "UserPoolId") | .OutputValue')
CLIENT_ID=$(echo "$STACK_JSON" | jq -r '.[] | select(.OutputKey == "UserPoolClientId") | .OutputValue')

if [ -z "$USER_POOL_ID" ] || [ "$USER_POOL_ID" = "null" ]; then
  echo -e "${RED}Error: Could not read UserPoolId from stack outputs${NC}"; exit 1
fi

# Create user
echo "Creating user '$DEMO_USERNAME'..."
aws cognito-idp admin-create-user \
  --user-pool-id "$USER_POOL_ID" \
  --username "$DEMO_USERNAME" \
  --temporary-password "Temp1234!" \
  --message-action SUPPRESS \
  --user-attributes Name=email,Value=demo@clearsettle.demo \
  --region "$AWS_REGION" \
  --output text > /dev/null

# Set permanent password (skips forced-change-password flow)
aws cognito-idp admin-set-user-password \
  --user-pool-id "$USER_POOL_ID" \
  --username "$DEMO_USERNAME" \
  --password "$DEMO_PASSWORD" \
  --permanent \
  --region "$AWS_REGION"

echo -e "${GREEN}Demo user created.${NC}"
echo ""
echo "  Username: $DEMO_USERNAME"
echo "  Password: $DEMO_PASSWORD"
echo ""

# Get a token to confirm it works
TOKEN=$(aws cognito-idp initiate-auth \
  --auth-flow USER_PASSWORD_AUTH \
  --client-id "$CLIENT_ID" \
  --auth-parameters USERNAME="$DEMO_USERNAME",PASSWORD="$DEMO_PASSWORD" \
  --region "$AWS_REGION" \
  --query "AuthenticationResult.IdToken" \
  --output text 2>/dev/null) && \
  echo -e "${GREEN}Login verified — token obtained successfully.${NC}" || \
  echo "Warning: Could not verify login. Check Cognito settings."

API_URL=$(echo "$STACK_JSON" | jq -r '.[] | select(.OutputKey == "ApiUrl") | .OutputValue')
echo ""
echo "Test the API:"
echo "  curl $API_URL/health"
echo "  curl -H \"Authorization: \$TOKEN\" $API_URL/participants"
echo ""
echo "Get a token anytime:"
echo "  TOKEN=\$(aws cognito-idp initiate-auth \\"
echo "    --auth-flow USER_PASSWORD_AUTH \\"
echo "    --client-id $CLIENT_ID \\"
echo "    --auth-parameters USERNAME=demo,PASSWORD=DemoPass123! \\"
echo "    --region $AWS_REGION \\"
echo "    --query \"AuthenticationResult.IdToken\" \\"
echo "    --output text)"
