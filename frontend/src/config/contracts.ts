// Contract addresses loaded from environment
export const CONTRACTS = {
  complianceAllowlist: (import.meta.env.VITE_COMPLIANCE_ALLOWLIST_ADDRESS ?? '0x') as `0x${string}`,
  tokenizedAsset: (import.meta.env.VITE_TOKENIZED_ASSET_ADDRESS ?? '0x') as `0x${string}`,
  mockUSDC: (import.meta.env.VITE_MOCK_USDC_ADDRESS ?? '0x') as `0x${string}`,
  dvpSettlement: (import.meta.env.VITE_DVP_SETTLEMENT_ADDRESS ?? '0x') as `0x${string}`,
} as const;

export const API_URL = import.meta.env.VITE_API_GATEWAY_URL ?? 'http://localhost:3001';

// Minimal ABIs — only the functions the frontend calls
export const ERC20_ABI = [
  {
    name: 'approve',
    type: 'function',
    stateMutability: 'nonpayable',
    inputs: [
      { name: 'spender', type: 'address' },
      { name: 'amount', type: 'uint256' },
    ],
    outputs: [{ type: 'bool' }],
  },
  {
    name: 'balanceOf',
    type: 'function',
    stateMutability: 'view',
    inputs: [{ name: 'account', type: 'address' }],
    outputs: [{ type: 'uint256' }],
  },
  {
    name: 'allowance',
    type: 'function',
    stateMutability: 'view',
    inputs: [
      { name: 'owner', type: 'address' },
      { name: 'spender', type: 'address' },
    ],
    outputs: [{ type: 'uint256' }],
  },
  {
    name: 'totalSupply',
    type: 'function',
    stateMutability: 'view',
    inputs: [],
    outputs: [{ type: 'uint256' }],
  },
] as const;

export const TOKENIZED_ASSET_ABI = [
  ...ERC20_ABI,
  {
    name: 'mint',
    type: 'function',
    stateMutability: 'nonpayable',
    inputs: [
      { name: 'to', type: 'address' },
      { name: 'amount', type: 'uint256' },
    ],
    outputs: [],
  },
] as const;

export const MOCK_USDC_ABI = [
  ...ERC20_ABI,
  {
    name: 'mint',
    type: 'function',
    stateMutability: 'nonpayable',
    inputs: [
      { name: 'to', type: 'address' },
      { name: 'amount', type: 'uint256' },
    ],
    outputs: [],
  },
] as const;

export const DVP_SETTLEMENT_ABI = [
  {
    name: 'createTrade',
    type: 'function',
    stateMutability: 'nonpayable',
    inputs: [
      { name: 'tradeId', type: 'bytes32' },
      { name: 'buyer', type: 'address' },
      { name: 'seller', type: 'address' },
      { name: 'assetToken', type: 'address' },
      { name: 'assetAmount', type: 'uint256' },
      { name: 'stablecoin', type: 'address' },
      { name: 'stablecoinAmount', type: 'uint256' },
      { name: 'timeoutSeconds', type: 'uint256' },
    ],
    outputs: [],
  },
  {
    name: 'depositStablecoin',
    type: 'function',
    stateMutability: 'nonpayable',
    inputs: [{ name: 'tradeId', type: 'bytes32' }],
    outputs: [],
  },
  {
    name: 'depositAssetToken',
    type: 'function',
    stateMutability: 'nonpayable',
    inputs: [{ name: 'tradeId', type: 'bytes32' }],
    outputs: [],
  },
  {
    name: 'refund',
    type: 'function',
    stateMutability: 'nonpayable',
    inputs: [{ name: 'tradeId', type: 'bytes32' }],
    outputs: [],
  },
  {
    name: 'settle',
    type: 'function',
    stateMutability: 'nonpayable',
    inputs: [{ name: 'tradeId', type: 'bytes32' }],
    outputs: [],
  },
  {
    name: 'canSettle',
    type: 'function',
    stateMutability: 'view',
    inputs: [{ name: 'tradeId', type: 'bytes32' }],
    outputs: [
      { name: 'ok', type: 'bool' },
      { name: 'reason', type: 'uint8' },
    ],
  },
  {
    name: 'getTrade',
    type: 'function',
    stateMutability: 'view',
    inputs: [{ name: 'tradeId', type: 'bytes32' }],
    outputs: [
      {
        name: '',
        type: 'tuple',
        components: [
          { name: 'tradeId', type: 'bytes32' },
          { name: 'buyer', type: 'address' },
          { name: 'seller', type: 'address' },
          { name: 'assetToken', type: 'address' },
          { name: 'assetAmount', type: 'uint256' },
          { name: 'stablecoin', type: 'address' },
          { name: 'stablecoinAmount', type: 'uint256' },
          { name: 'createdAt', type: 'uint256' },
          { name: 'expiresAt', type: 'uint256' },
          { name: 'status', type: 'uint8' },
          { name: 'buyerDeposited', type: 'bool' },
          { name: 'sellerDeposited', type: 'bool' },
        ],
      },
    ],
  },
  {
    name: 'TradeCreated',
    type: 'event',
    inputs: [
      { name: 'tradeId', type: 'bytes32', indexed: true },
      { name: 'buyer', type: 'address', indexed: false },
      { name: 'seller', type: 'address', indexed: false },
      { name: 'timestamp', type: 'uint256', indexed: false },
    ],
  },
  {
    name: 'DepositReceived',
    type: 'event',
    inputs: [
      { name: 'tradeId', type: 'bytes32', indexed: true },
      { name: 'depositor', type: 'address', indexed: false },
      { name: 'amount', type: 'uint256', indexed: false },
      { name: 'isStablecoin', type: 'bool', indexed: false },
    ],
  },
  {
    name: 'Settled',
    type: 'event',
    inputs: [
      { name: 'tradeId', type: 'bytes32', indexed: true },
      { name: 'buyer', type: 'address', indexed: false },
      { name: 'seller', type: 'address', indexed: false },
      { name: 'timestamp', type: 'uint256', indexed: false },
    ],
  },
  {
    name: 'Refunded',
    type: 'event',
    inputs: [
      { name: 'tradeId', type: 'bytes32', indexed: true },
      { name: 'timestamp', type: 'uint256', indexed: false },
    ],
  },
] as const;
