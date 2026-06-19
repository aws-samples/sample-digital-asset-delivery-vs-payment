import { useState, useEffect } from 'react';
import { useAccount, useReadContract, useWriteContract, useWaitForTransactionReceipt } from 'wagmi';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { formatUnits } from 'viem';
import { CONTRACTS, ERC20_ABI, TOKENIZED_ASSET_ABI, MOCK_USDC_ABI, DVP_SETTLEMENT_ABI } from '../config/contracts';
import { fetchTrades, fetchListings, buyListing, updateTradeStatus, fetchParticipants, type Trade, type Listing } from '../hooks/useApi';
import { TransactionStatus } from '../components/TransactionStatus';
import { StatusBadge } from '../components/StatusBadge';
import { EtherscanLink } from '../components/EtherscanLink';

// Helper to get participant name by wallet address
function useParticipantLookup() {
  const { data: participants = [] } = useQuery({
    queryKey: ['participants'],
    queryFn: fetchParticipants,
    staleTime: 30000,
  });

  const lookup = (address: string): { name: string; role: string } | null => {
    const p = participants.find(p => p.walletAddress.toLowerCase() === address.toLowerCase());
    return p ? { name: p.name, role: p.role } : null;
  };

  return lookup;
}

// Component to display wallet with name
function ParticipantDisplay({ address }: { address: string }) {
  const lookup = useParticipantLookup();
  const info = lookup(address);
  
  return (
    <div className="flex flex-col">
      {info && (
        <span className="text-xs font-medium text-gray-700">{info.name}</span>
      )}
      <EtherscanLink type="address" value={address} />
    </div>
  );
}

/* ── DepositInterface ───────────────────────────────────── */

function DepositInterface({ trade, onDepositComplete }: { trade: Trade; onDepositComplete: () => void }) {
  const [isApproved, setIsApproved] = useState(false);
  const [isDeposited, setIsDeposited] = useState(trade.buyerDeposited || false);
  const [isApproving, setIsApproving] = useState(false);
  const [isDepositing, setIsDepositing] = useState(false);
  const { writeContract, data: hash, isPending, reset } = useWriteContract();

  const { isSuccess: txConfirmed } = useWaitForTransactionReceipt({ hash });

  // Handle transaction confirmations
  useEffect(() => {
    if (txConfirmed && hash) {
      if (isApproving) {
        setIsApproved(true);
        setIsApproving(false);
        reset();
      } else if (isDepositing) {
        updateTradeStatus(trade.tradeId, { buyerDeposited: true, txHash: hash })
          .then(() => {
            setIsDeposited(true);
            onDepositComplete();
            setIsDepositing(false);
            reset();
          })
          .catch(err => {
            console.error('Failed to update trade status:', err);
            setIsDepositing(false);
          });
      }
    }
  }, [txConfirmed, isApproving, isDepositing, trade.tradeId, hash, onDepositComplete, reset]);

  const approve = () => {
    setIsApproving(true);
    // Convert stablecoin amount to proper decimals (USDC has 6 decimals)
    const amountWithDecimals = BigInt(Math.floor(parseFloat(trade.stablecoinAmount) * 1e6));
    writeContract({
      address: CONTRACTS.mockUSDC,
      abi: ERC20_ABI,
      functionName: 'approve',
      args: [CONTRACTS.dvpSettlement, amountWithDecimals],
    });
  };

  const deposit = () => {
    setIsDepositing(true);
    writeContract({
      address: CONTRACTS.dvpSettlement,
      abi: DVP_SETTLEMENT_ABI,
      functionName: 'depositStablecoin',
      args: [trade.tradeId as `0x${string}`],
    });
  };

  if (isDeposited) {
    return (
      <div className="flex items-center gap-2 mt-2">
        <span className="bg-green-100 text-green-800 rounded px-3 py-1 text-xs font-medium">
          ✓ Deposited
        </span>
      </div>
    );
  }

  return (
    <div className="flex items-center gap-2 mt-2">
      {isApproved ? (
        <span className="bg-green-100 text-green-800 rounded px-3 py-1 text-xs font-medium">
          ✓ Approved
        </span>
      ) : (
        <button
          onClick={approve}
          disabled={isPending || isApproving}
          className="bg-yellow-500 text-white rounded px-3 py-1 text-xs hover:bg-yellow-600 disabled:opacity-50"
        >
          {isApproving ? 'Approving…' : 'Approve USDC'}
        </button>
      )}
      <button
        onClick={deposit}
        disabled={isPending || isDepositing || !isApproved}
        className={`rounded px-3 py-1 text-xs text-white ${
          isApproved 
            ? 'bg-green-600 hover:bg-green-700' 
            : 'bg-gray-400 cursor-not-allowed'
        } disabled:opacity-50`}
      >
        {isDepositing ? 'Depositing…' : 'Deposit USDC'}
      </button>
      <TransactionStatus hash={hash} />
    </div>
  );
}

/* ── MintUSDC ───────────────────────────────────────────── */

function MintUSDC() {
  const { address } = useAccount();
  const queryClient = useQueryClient();
  const { writeContract, data: hash, isPending } = useWriteContract();
  const { isSuccess } = useWaitForTransactionReceipt({ hash });

  useEffect(() => {
    if (isSuccess) queryClient.invalidateQueries({ queryKey: ['portfolio'] });
  }, [isSuccess, queryClient]);

  const mint = () => {
    writeContract({
      address: CONTRACTS.mockUSDC,
      abi: MOCK_USDC_ABI,
      functionName: 'mint',
      args: [address!, BigInt(10_000 * 1e6)], // 10,000 USDC (6 decimals)
    });
  };

  return (
    <section className="bg-white rounded-lg border border-dashed border-yellow-400 p-4">
      <h2 className="font-semibold mb-1">Demo: Get Test USDC</h2>
      <p className="text-xs text-gray-500 mb-3">Mints 10,000 mock USDC to your wallet for testing</p>
      <button
        onClick={mint}
        disabled={isPending || !address}
        className="bg-blue-600 text-white rounded px-4 py-2 text-sm hover:bg-blue-700 disabled:opacity-50"
      >
        {isPending ? 'Minting…' : 'Get Test USDC'}
      </button>
      <TransactionStatus hash={hash} />
    </section>
  );
}

/* ── AvailableTrades ────────────────────────────────────── */

function AvailableTrades() {
  const { address } = useAccount();
  const queryClient = useQueryClient();

  const { data: trades = [] } = useQuery({
    queryKey: ['investorTrades', address],
    queryFn: () => fetchTrades({ buyer: address! }),
    enabled: !!address,
    refetchInterval: 5000,
  });

  const pending = trades.filter(t => t.status === 'PENDING' || t.status === 'READY_FOR_SETTLEMENT');

  const handleDepositComplete = () => {
    queryClient.invalidateQueries({ queryKey: ['investorTrades'] });
  };

  return (
    <section className="bg-white rounded-lg border p-4">
      <h2 className="font-semibold mb-3">Available Trades</h2>
      {pending.length === 0 ? (
        <p className="text-sm text-gray-500">No trades awaiting your deposit.</p>
      ) : (
        <div className="space-y-3">
          {pending.map(t => (
            <div key={t.tradeId} className="border rounded p-3 text-sm">
              <div className="flex items-center justify-between mb-2">
                <span className="font-mono text-xs text-gray-500">{t.tradeId.slice(0, 10)}…</span>
                <StatusBadge status={t.status} />
              </div>
              <p>Seller: <EtherscanLink type="address" value={t.seller} /></p>
              <p>Asset Amount: {t.assetAmount}</p>
              <p>Price: {t.stablecoinAmount} USDC</p>
              {t.status === 'PENDING' && <DepositInterface trade={t} onDepositComplete={handleDepositComplete} />}
            </div>
          ))}
        </div>
      )}
    </section>
  );
}


/* ── Portfolio ──────────────────────────────────────────── */

function Portfolio() {
  const { address } = useAccount();

  const { data: tokenBalance } = useReadContract({
    address: CONTRACTS.tokenizedAsset,
    abi: TOKENIZED_ASSET_ABI,
    functionName: 'balanceOf',
    args: [address!],
    query: { enabled: !!address },
  });

  const { data: usdcBalance } = useReadContract({
    address: CONTRACTS.mockUSDC,
    abi: ERC20_ABI,
    functionName: 'balanceOf',
    args: [address!],
    query: { enabled: !!address },
  });

  return (
    <section className="bg-white rounded-lg border p-4">
      <h2 className="font-semibold mb-3">Portfolio</h2>
      <div className="grid grid-cols-2 gap-4 text-sm">
        <div>
          <p className="text-gray-500">Token Holdings</p>
          <p className="text-lg font-mono">{tokenBalance != null ? formatUnits(tokenBalance, 18) : '—'}</p>
        </div>
        <div>
          <p className="text-gray-500">USDC Balance</p>
          <p className="text-lg font-mono">{usdcBalance != null ? formatUnits(usdcBalance, 6) : '—'}</p>
        </div>
      </div>
    </section>
  );
}

/* ── SettlementHistory (Investor = buyer) ───────────────── */

function InvestorSettlementHistory() {
  const { address } = useAccount();

  const { data: trades = [] } = useQuery({
    queryKey: ['investorSettled', address],
    queryFn: () => fetchTrades({ buyer: address!, status: 'SETTLED' }),
    enabled: !!address,
    refetchInterval: 5000,
  });

  return (
    <section className="bg-white rounded-lg border p-4">
      <h2 className="font-semibold mb-3">Settlement History</h2>
      {trades.length === 0 ? (
        <p className="text-sm text-gray-500">No settled trades yet.</p>
      ) : (
        <table className="w-full text-sm">
          <thead>
            <tr className="text-left text-gray-500 border-b">
              <th className="pb-2">Trade</th>
              <th className="pb-2">Seller</th>
              <th className="pb-2">Amount</th>
              <th className="pb-2">Price</th>
              <th className="pb-2">Status</th>
              <th className="pb-2">Tx</th>
            </tr>
          </thead>
          <tbody>
            {trades.map(t => (
              <tr key={t.tradeId} className="border-b last:border-0">
                <td className="py-2 font-mono text-xs">{t.tradeId.slice(0, 10)}…</td>
                <td><ParticipantDisplay address={t.seller} /></td>
                <td>{t.assetAmount}</td>
                <td>{t.stablecoinAmount} USDC</td>
                <td><StatusBadge status={t.status} /></td>
                <td>{t.txHash ? <EtherscanLink type="tx" value={t.txHash} /> : '—'}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </section>
  );
}

/* ── Marketplace ─────────────────────────────────────────── */

function Marketplace() {
  const { address } = useAccount();
  const queryClient = useQueryClient();
  const [buying, setBuying] = useState<string | null>(null);

  const { data: listings = [] } = useQuery({
    queryKey: ['marketplace'],
    queryFn: fetchListings,
    refetchInterval: 10_000,
  });

  // Only show listings from other sellers
  const available = listings.filter(l => l.seller.toLowerCase() !== address?.toLowerCase());

  const handleBuy = async (listing: Listing) => {
    if (!address) return;
    setBuying(listing.listingId);
    try {
      await buyListing(listing.listingId, address);
      queryClient.invalidateQueries({ queryKey: ['marketplace'] });
      queryClient.invalidateQueries({ queryKey: ['investorTrades'] });
      alert(`Trade created! Deposit ${listing.totalPrice} USDC to complete the purchase.`);
    } catch (err) {
      alert(`Buy failed: ${(err as Error).message}`);
    } finally {
      setBuying(null);
    }
  };

  return (
    <section className="bg-white rounded-lg border p-4">
      <h2 className="font-semibold mb-3">Marketplace</h2>
      {available.length === 0 ? (
        <p className="text-sm text-gray-500">No assets listed for sale.</p>
      ) : (
        <div className="space-y-3">
          {available.map(l => (
            <div key={l.listingId} className="border rounded p-3 text-sm">
              <div className="flex justify-between items-start">
                <div>
                  <p className="font-medium">{l.assetAmount} tokens @ {l.pricePerUnit} USDC each</p>
                  <p className="text-gray-600">Total: {l.totalPrice} USDC</p>
                  <p className="text-xs text-gray-400">Seller: <EtherscanLink type="address" value={l.seller} /></p>
                  {l.description && <p className="text-xs text-gray-500 mt-1">{l.description}</p>}
                </div>
                <button onClick={() => handleBuy(l)} disabled={buying === l.listingId}
                  className="bg-green-600 text-white rounded px-4 py-2 text-sm hover:bg-green-700 disabled:opacity-50">
                  {buying === l.listingId ? 'Buying…' : 'Buy'}
                </button>
              </div>
            </div>
          ))}
        </div>
      )}
    </section>
  );
}

/* ── InvestorPortal ─────────────────────────────────────── */

export default function InvestorPortal() {
  const { isConnected } = useAccount();

  if (!isConnected) {
    return (
      <div className="text-center py-12">
        <h1 className="text-2xl font-bold mb-2">Buyer Portal</h1>
        <p className="text-gray-500">Connect your wallet to get started.</p>
      </div>
    );
  }

  return (
    <div>
      <h1 className="text-2xl font-bold mb-4">Buyer Portal</h1>
      <div className="grid gap-6">
        <div className="grid md:grid-cols-2 gap-6">
          <MintUSDC />
          <Portfolio />
        </div>
        <Marketplace />
        <div className="grid md:grid-cols-2 gap-6">
          <AvailableTrades />
        </div>
        <InvestorSettlementHistory />
      </div>
    </div>
  );
}
