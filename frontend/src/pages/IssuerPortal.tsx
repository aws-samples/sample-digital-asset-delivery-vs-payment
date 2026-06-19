import { useState, useEffect } from 'react';
import { useAccount, useReadContract, useWriteContract, useWaitForTransactionReceipt } from 'wagmi';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { parseUnits, formatUnits } from 'viem';
import { CONTRACTS, TOKENIZED_ASSET_ABI, DVP_SETTLEMENT_ABI } from '../config/contracts';
import { fetchTrades, createListing, fetchListings, deleteListing, updateTradeStatus, fetchParticipants, type Trade } from '../hooks/useApi';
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

/* ── MintTokens ─────────────────────────────────────────── */

function MintTokens() {
  const [to, setTo] = useState('');
  const [amount, setAmount] = useState('');
  const { writeContract, data: hash, isPending, reset } = useWriteContract();

  const submit = (e: React.FormEvent) => {
    e.preventDefault();
    if (!to || !amount) return;
    writeContract({
      address: CONTRACTS.tokenizedAsset,
      abi: TOKENIZED_ASSET_ABI,
      functionName: 'mint',
      args: [to as `0x${string}`, parseUnits(amount, 18)],
    });
  };

  return (
    <section className="bg-white rounded-lg border p-4 border-dashed border-yellow-400">
      <h2 className="font-semibold mb-1">Demo: Get Test Tokens</h2>
      <p className="text-xs text-gray-500 mb-3">Simulates seller already having tokens from a prior issuance</p>
      <form onSubmit={submit} className="flex flex-col gap-2">
        <input
          className="border rounded px-3 py-2 text-sm"
          placeholder="Recipient address (0x…)"
          value={to}
          onChange={e => setTo(e.target.value)}
        />
        <input
          className="border rounded px-3 py-2 text-sm"
          placeholder="Amount"
          type="number"
          min="0"
          step="any"
          value={amount}
          onChange={e => setAmount(e.target.value)}
        />
        <button
          type="submit"
          disabled={isPending}
          className="bg-blue-600 text-white rounded px-4 py-2 text-sm hover:bg-blue-700 disabled:opacity-50"
        >
          {isPending ? 'Minting…' : 'Get Test Tokens'}
        </button>
      </form>
      <TransactionStatus hash={hash} />
      {hash && (
        <button onClick={() => reset()} className="text-xs text-gray-500 mt-1 hover:underline">
          Reset
        </button>
      )}
    </section>
  );
}

/* ── AssetInventory ─────────────────────────────────────── */

function AssetInventory() {
  const { address } = useAccount();

  const { data: balance } = useReadContract({
    address: CONTRACTS.tokenizedAsset,
    abi: TOKENIZED_ASSET_ABI,
    functionName: 'balanceOf',
    args: [address!],
    query: { enabled: !!address },
  });

  const { data: totalSupply } = useReadContract({
    address: CONTRACTS.tokenizedAsset,
    abi: TOKENIZED_ASSET_ABI,
    functionName: 'totalSupply',
  });

  const formatBalance = (value: bigint) => {
    const formatted = parseFloat(formatUnits(value, 18));
    return Number.isInteger(formatted) ? formatted.toString() : formatted.toFixed(2);
  };

  return (
    <section className="bg-white rounded-lg border p-4">
      <h2 className="font-semibold mb-3">Asset Inventory</h2>
      <div className="grid grid-cols-2 gap-4 text-sm">
        <div>
          <p className="text-gray-500">Your Balance</p>
          <p className="text-lg font-mono">{balance != null ? formatBalance(balance) : '—'}</p>
        </div>
        <div>
          <p className="text-gray-500">Total Supply</p>
          <p className="text-lg font-mono">{totalSupply != null ? formatBalance(totalSupply) : '—'}</p>
        </div>
      </div>
    </section>
  );
}


/* ── PendingTrades (Issuer = seller) ────────────────────── */

function PendingTrades() {
  const { address } = useAccount();
  const queryClient = useQueryClient();
  const { writeContract, data: hash, isPending } = useWriteContract();
  const [depositingTradeId, setDepositingTradeId] = useState<string | null>(null);
  const [approvingTradeId, setApprovingTradeId] = useState<string | null>(null);
  const [approvedTrades, setApprovedTrades] = useState<Set<string>>(new Set());
  const [processedHash, setProcessedHash] = useState<string | null>(null);

  const { data: trades = [] } = useQuery({
    queryKey: ['issuerPendingTrades', address],
    queryFn: () => fetchTrades({ seller: address!, status: 'PENDING' }),
    enabled: !!address,
    refetchInterval: 5000,
  });

  // Wait for transaction receipt
  const { isSuccess: txConfirmed } = useWaitForTransactionReceipt({ hash });

  // Handle transaction confirmation with useEffect
  useEffect(() => {
    if (txConfirmed && hash && hash !== processedHash) {
      setProcessedHash(hash);
      
      if (approvingTradeId) {
        // Approval confirmed - update UI state
        setApprovedTrades(prev => new Set(prev).add(approvingTradeId));
        setApprovingTradeId(null);
      } else if (depositingTradeId) {
        // Deposit confirmed - update backend
        updateTradeStatus(depositingTradeId, { sellerDeposited: true, txHash: hash })
          .then(() => {
            queryClient.invalidateQueries({ queryKey: ['issuerPendingTrades'] });
            setDepositingTradeId(null);
          })
          .catch(err => {
            console.error('Failed to update trade status:', err);
            setDepositingTradeId(null);
          });
      }
    }
  }, [txConfirmed, hash, processedHash, approvingTradeId, depositingTradeId, queryClient]);

  const approveTokens = (trade: Trade) => {
    setApprovingTradeId(trade.tradeId);
    setProcessedHash(null);
    // Asset token has 18 decimals
    const amountWithDecimals = parseUnits(trade.assetAmount, 18);
    writeContract({
      address: CONTRACTS.tokenizedAsset,
      abi: TOKENIZED_ASSET_ABI,
      functionName: 'approve',
      args: [CONTRACTS.dvpSettlement, amountWithDecimals],
    });
  };

  const depositAsset = (tradeId: string) => {
    setDepositingTradeId(tradeId);
    setProcessedHash(null);
    writeContract({
      address: CONTRACTS.dvpSettlement,
      abi: DVP_SETTLEMENT_ABI,
      functionName: 'depositAssetToken',
      args: [tradeId as `0x${string}`],
    });
  };

  const isApproved = (tradeId: string) => approvedTrades.has(tradeId);
  const isDeposited = (trade: Trade) => trade.sellerDeposited;

  return (
    <section className="bg-white rounded-lg border p-4">
      <h2 className="font-semibold mb-3">Pending Trades (Deposit Required)</h2>
      {trades.length === 0 ? (
        <p className="text-sm text-gray-500">No pending trades.</p>
      ) : (
        <div className="space-y-3">
          {trades.map(t => (
            <div key={t.tradeId} className="border rounded p-3 text-sm flex items-center justify-between">
              <div>
                <p className="font-mono text-xs text-gray-500">{t.tradeId.slice(0, 10)}…</p>
                <p>Asset: {t.assetAmount} → Buyer: <EtherscanLink type="address" value={t.buyer} /></p>
                <p>Price: {t.stablecoinAmount} USDC</p>
                <StatusBadge status={t.status} />
              </div>
              <div className="flex gap-2">
                {isDeposited(t) ? (
                  <span className="bg-green-100 text-green-800 rounded px-3 py-1 text-xs font-medium">
                    ✓ Deposited
                  </span>
                ) : (
                  <>
                    {isApproved(t.tradeId) ? (
                      <span className="bg-green-100 text-green-800 rounded px-3 py-1 text-xs font-medium">
                        ✓ Approved
                      </span>
                    ) : (
                      <button
                        onClick={() => approveTokens(t)}
                        disabled={isPending || approvingTradeId === t.tradeId}
                        className="bg-yellow-500 text-white rounded px-3 py-1 text-xs hover:bg-yellow-600 disabled:opacity-50"
                      >
                        {approvingTradeId === t.tradeId ? 'Approving…' : 'Approve'}
                      </button>
                    )}
                    <button
                      onClick={() => depositAsset(t.tradeId)}
                      disabled={isPending || depositingTradeId === t.tradeId || !isApproved(t.tradeId)}
                      className={`rounded px-3 py-1 text-xs text-white ${
                        isApproved(t.tradeId) 
                          ? 'bg-green-600 hover:bg-green-700' 
                          : 'bg-gray-400 cursor-not-allowed'
                      } disabled:opacity-50`}
                    >
                      {depositingTradeId === t.tradeId ? 'Depositing…' : 'Deposit'}
                    </button>
                  </>
                )}
              </div>
            </div>
          ))}
        </div>
      )}
      <TransactionStatus hash={hash} />
    </section>
  );
}

/* ── SettlementHistory (Issuer = seller) ────────────────── */

function IssuerSettlementHistory() {
  const { address } = useAccount();

  const { data: trades = [] } = useQuery({
    queryKey: ['issuerSettled', address],
    queryFn: () => fetchTrades({ seller: address!, status: 'SETTLED' }),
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
              <th className="pb-2">Buyer</th>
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
                <td><ParticipantDisplay address={t.buyer} /></td>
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

/* ── ListForSale ─────────────────────────────────────────── */

function ListForSale() {
  const { address } = useAccount();
  const queryClient = useQueryClient();
  const [form, setForm] = useState({ assetAmount: '', pricePerUnit: '', description: '' });
  const [submitting, setSubmitting] = useState(false);
  const [result, setResult] = useState<string | null>(null);

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    setSubmitting(true);
    setResult(null);
    try {
      const listing = await createListing({
        seller: address,
        assetToken: CONTRACTS.tokenizedAsset,
        assetAmount: form.assetAmount,
        stablecoin: CONTRACTS.mockUSDC,
        pricePerUnit: form.pricePerUnit,
        description: form.description,
      });
      setResult(`Listed: ${listing.assetAmount} tokens at ${listing.pricePerUnit} USDC each`);
      setForm({ assetAmount: '', pricePerUnit: '', description: '' });
      queryClient.invalidateQueries({ queryKey: ['myListings'] });
    } catch (err) {
      setResult(`Error: ${(err as Error).message}`);
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <section className="bg-white rounded-lg border p-4">
      <h2 className="font-semibold mb-3">List Tokens for Sale</h2>
      <form onSubmit={submit} className="flex flex-col gap-2">
        <input className="border rounded px-3 py-2 text-sm" placeholder="Token amount" type="number" min="1"
          value={form.assetAmount} onChange={e => setForm(f => ({ ...f, assetAmount: e.target.value }))} required />
        <input className="border rounded px-3 py-2 text-sm" placeholder="Price per token (USDC)" type="number" min="0" step="any"
          value={form.pricePerUnit} onChange={e => setForm(f => ({ ...f, pricePerUnit: e.target.value }))} required />
        <input className="border rounded px-3 py-2 text-sm" placeholder="Description (optional)"
          value={form.description} onChange={e => setForm(f => ({ ...f, description: e.target.value }))} />
        <button type="submit" disabled={submitting}
          className="bg-purple-600 text-white rounded px-4 py-2 text-sm hover:bg-purple-700 disabled:opacity-50">
          {submitting ? 'Listing…' : 'List for Sale'}
        </button>
      </form>
      {result && <p className="text-sm mt-2 text-gray-700">{result}</p>}
    </section>
  );
}

/* ── MyListings ──────────────────────────────────────────── */

function MyListings() {
  const { address } = useAccount();
  const queryClient = useQueryClient();
  const [removing, setRemoving] = useState<string | null>(null);

  const { data: allListings = [] } = useQuery({
    queryKey: ['myListings', address],
    queryFn: fetchListings,
    enabled: !!address,
    refetchInterval: 10_000,
  });

  const myListings = allListings.filter(l => l.seller.toLowerCase() === address?.toLowerCase());

  const handleRemove = async (id: string) => {
    setRemoving(id);
    try {
      await deleteListing(id);
      queryClient.invalidateQueries({ queryKey: ['myListings'] });
    } catch (err) {
      alert((err as Error).message);
    } finally {
      setRemoving(null);
    }
  };

  return (
    <section className="bg-white rounded-lg border p-4">
      <h2 className="font-semibold mb-3">My Listings</h2>
      {myListings.length === 0 ? (
        <p className="text-sm text-gray-500">No active listings.</p>
      ) : (
        <div className="space-y-2">
          {myListings.map(l => (
            <div key={l.listingId} className="border rounded p-3 text-sm flex justify-between items-center">
              <div>
                <p>{l.assetAmount} tokens @ {l.pricePerUnit} USDC each = {l.totalPrice} USDC total</p>
                {l.description && <p className="text-gray-500 text-xs">{l.description}</p>}
                <StatusBadge status={l.status} />
              </div>
              {l.status === 'ACTIVE' && (
                <button onClick={() => handleRemove(l.listingId)} disabled={removing === l.listingId}
                  className="bg-red-500 text-white rounded px-3 py-1 text-xs hover:bg-red-600 disabled:opacity-50">
                  {removing === l.listingId ? 'Removing…' : 'Remove'}
                </button>
              )}
            </div>
          ))}
        </div>
      )}
    </section>
  );
}

/* ── IssuerPortal ───────────────────────────────────────── */

export default function IssuerPortal() {
  const { isConnected } = useAccount();

  if (!isConnected) {
    return (
      <div className="text-center py-12">
        <h1 className="text-2xl font-bold mb-2">Seller Portal</h1>
        <p className="text-gray-500">Connect your wallet to get started.</p>
      </div>
    );
  }

  return (
    <div>
      <h1 className="text-2xl font-bold mb-4">Seller Portal</h1>
      <div className="grid gap-6">
        <div className="grid md:grid-cols-2 gap-6">
          <MintTokens />
          <AssetInventory />
        </div>
        <div className="grid md:grid-cols-2 gap-6">
          <ListForSale />
          <MyListings />
        </div>
        <PendingTrades />
        <IssuerSettlementHistory />
      </div>
    </div>
  );
}
