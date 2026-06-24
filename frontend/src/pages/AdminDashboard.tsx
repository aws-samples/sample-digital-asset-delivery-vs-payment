import { useState } from 'react';
import { useAccount, usePublicClient, useWriteContract } from 'wagmi';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { CONTRACTS, DVP_SETTLEMENT_ABI } from '../config/contracts';
import {
  fetchParticipants,
  fetchTrades,
  fetchAuditLog,
  createParticipant,
  approveParticipant,
  deleteParticipant,
  updateParticipant,
  updateTradeStatus,
  type Participant,
} from '../hooks/useApi';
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
function ParticipantDisplay({ address, showRole = false }: { address: string; showRole?: boolean }) {
  const lookup = useParticipantLookup();
  const info = lookup(address);
  
  return (
    <div className="flex flex-col">
      {info && (
        <span className="text-xs font-medium text-gray-700">
          {info.name} {showRole && <span className="text-gray-400">({info.role})</span>}
        </span>
      )}
      <EtherscanLink type="address" value={address} />
    </div>
  );
}

/* ── ParticipantManagement ──────────────────────────────── */

function ParticipantManagement() {
  const queryClient = useQueryClient();
  const [approving, setApproving] = useState<string | null>(null);
  const [deleting, setDeleting] = useState<string | null>(null);
  const [showForm, setShowForm] = useState(false);
  const [newParticipant, setNewParticipant] = useState({ walletAddress: '', name: '', role: 'ISSUER' });
  const [creating, setCreating] = useState(false);
  const [createResult, setCreateResult] = useState<string | null>(null);
  const [editing, setEditing] = useState<Participant | null>(null);
  const [editName, setEditName] = useState('');
  const [saving, setSaving] = useState(false);

  const { data: participants = [] } = useQuery({
    queryKey: ['participants'],
    queryFn: fetchParticipants,
    refetchInterval: 10_000,
  });

  const handleApprove = async (p: Participant) => {
    setApproving(p.walletAddress);
    try {
      await approveParticipant(p.walletAddress);
      queryClient.invalidateQueries({ queryKey: ['participants'] });
    } catch (err) {
      alert(`Approval failed: ${(err as Error).message}`);
    } finally {
      setApproving(null);
    }
  };

  const handleDelete = async (p: Participant) => {
    if (!confirm(`Delete ${p.name} (${p.walletAddress.slice(0, 10)}…)?`)) return;
    setDeleting(p.walletAddress);
    try {
      await deleteParticipant(p.walletAddress);
      queryClient.invalidateQueries({ queryKey: ['participants'] });
    } catch (err) {
      alert(`Delete failed: ${(err as Error).message}`);
    } finally {
      setDeleting(null);
    }
  };

  const handleEdit = (p: Participant) => {
    setEditing(p);
    setEditName(p.name);
  };

  const handleSaveEdit = async () => {
    if (!editing) return;
    setSaving(true);
    try {
      await updateParticipant(editing.walletAddress, { name: editName });
      queryClient.invalidateQueries({ queryKey: ['participants'] });
      setEditing(null);
    } catch (err) {
      alert(`Update failed: ${(err as Error).message}`);
    } finally {
      setSaving(false);
    }
  };

  const handleCreate = async (e: React.FormEvent) => {
    e.preventDefault();
    setCreating(true);
    setCreateResult(null);
    try {
      const p = await createParticipant(newParticipant);
      setCreateResult(`Created: ${p.name} (${p.walletAddress.slice(0, 10)}…)`);
      setNewParticipant({ walletAddress: '', name: '', role: 'ISSUER' });
      setShowForm(false);
      queryClient.invalidateQueries({ queryKey: ['participants'] });
    } catch (err) {
      setCreateResult(`Error: ${(err as Error).message}`);
    } finally {
      setCreating(false);
    }
  };

  return (
    <section className="bg-white rounded-lg border p-4">
      <div className="flex items-center justify-between mb-3">
        <h2 className="font-semibold">Participant Management</h2>
        <button
          onClick={() => setShowForm(!showForm)}
          className="bg-blue-600 text-white rounded px-3 py-1 text-xs hover:bg-blue-700"
        >
          {showForm ? 'Cancel' : '+ Add Participant'}
        </button>
      </div>

      {showForm && (
        <form onSubmit={handleCreate} className="mb-4 p-3 bg-gray-50 rounded border space-y-2">
          <input
            className="w-full border rounded px-3 py-2 text-sm"
            placeholder="Wallet address (0x…)"
            value={newParticipant.walletAddress}
            onChange={e => setNewParticipant(p => ({ ...p, walletAddress: e.target.value }))}
            required
          />
          <input
            className="w-full border rounded px-3 py-2 text-sm"
            placeholder="Name"
            value={newParticipant.name}
            onChange={e => setNewParticipant(p => ({ ...p, name: e.target.value }))}
            required
          />
          <select
            className="w-full border rounded px-3 py-2 text-sm"
            value={newParticipant.role}
            onChange={e => setNewParticipant(p => ({ ...p, role: e.target.value }))}
          >
            <option value="ISSUER">Issuer</option>
            <option value="INVESTOR">Investor</option>
          </select>
          <button
            type="submit"
            disabled={creating}
            className="bg-green-600 text-white rounded px-4 py-2 text-sm hover:bg-green-700 disabled:opacity-50 w-full"
          >
            {creating ? 'Creating…' : 'Create Participant'}
          </button>
        </form>
      )}

      {createResult && <p className="text-sm mb-3 text-gray-700">{createResult}</p>}
      {participants.length === 0 ? (
        <p className="text-sm text-gray-500">No participants registered.</p>
      ) : (
        <table className="w-full text-sm">
          <thead>
            <tr className="text-left text-gray-500 border-b">
              <th className="pb-2">Name</th>
              <th className="pb-2">Wallet</th>
              <th className="pb-2">Role</th>
              <th className="pb-2">KYC</th>
              <th className="pb-2"></th>
            </tr>
          </thead>
          <tbody>
            {participants.map(p => (
              <tr key={p.participantId} className="border-b last:border-0">
                <td className="py-2">
                  {editing?.walletAddress === p.walletAddress ? (
                    <input
                      className="border rounded px-2 py-1 text-sm w-full"
                      value={editName}
                      onChange={e => setEditName(e.target.value)}
                    />
                  ) : (
                    p.name
                  )}
                </td>
                <td><EtherscanLink type="address" value={p.walletAddress} /></td>
                <td>{p.role}</td>
                <td><StatusBadge status={p.kycStatus} /></td>
                <td>
                  {editing?.walletAddress === p.walletAddress ? (
                    <>
                      <button
                        onClick={handleSaveEdit}
                        disabled={saving}
                        className="bg-green-600 text-white rounded px-3 py-1 text-xs hover:bg-green-700 disabled:opacity-50"
                      >
                        {saving ? 'Saving…' : 'Save'}
                      </button>
                      <button
                        onClick={() => setEditing(null)}
                        className="bg-gray-400 text-white rounded px-3 py-1 text-xs hover:bg-gray-500 ml-1"
                      >
                        Cancel
                      </button>
                    </>
                  ) : (
                    <>
                      <button
                        onClick={() => handleEdit(p)}
                        className="bg-blue-500 text-white rounded px-3 py-1 text-xs hover:bg-blue-600"
                      >
                        Edit
                      </button>
                      {p.kycStatus === 'PENDING' && (
                        <button
                          onClick={() => handleApprove(p)}
                          disabled={approving === p.walletAddress}
                          className="bg-green-600 text-white rounded px-3 py-1 text-xs hover:bg-green-700 disabled:opacity-50 ml-1"
                        >
                          {approving === p.walletAddress ? 'Approving…' : 'Approve'}
                        </button>
                      )}
                      <button
                        onClick={() => handleDelete(p)}
                        disabled={deleting === p.walletAddress}
                        className="bg-red-500 text-white rounded px-3 py-1 text-xs hover:bg-red-600 disabled:opacity-50 ml-1"
                      >
                        {deleting === p.walletAddress ? 'Deleting…' : 'Delete'}
                      </button>
                    </>
                  )}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </section>
  );
}


/* ── TradeMonitor ───────────────────────────────────────── */

const SETTLEMENT_CHECK_LABELS = [
  'Ready for settlement',
  'Trade not found',
  'Trade is not ready for settlement',
  'Trade has expired',
  'Buyer deposit is missing',
  'Seller deposit is missing',
  'Buyer is not allowlisted',
  'Seller is not allowlisted',
  'Stablecoin escrow balance is insufficient',
  'Asset escrow balance is insufficient',
] as const;

function TradeMonitor() {
  const queryClient = useQueryClient();
  const [settling, setSettling] = useState<string | null>(null);
  const [refunding, setRefunding] = useState<string | null>(null);
  const publicClient = usePublicClient();
  const { writeContract } = useWriteContract();

  const { data: trades = [] } = useQuery({
    queryKey: ['allTrades'],
    queryFn: () => fetchTrades(),
    refetchInterval: 5000,
  });

  // Check if trade is expired (expiresAt is in milliseconds from backend)
  const isExpired = (trade: { expiresAt: number; status: string }) => {
    if (trade.status === 'SETTLED' || trade.status === 'REFUNDED') return false;
    return Date.now() > trade.expiresAt;
  };

  const handleSettle = async (tradeId: string) => {
    setSettling(tradeId);
    try {
      if (!publicClient) {
        alert('Settlement check unavailable: wallet network is not ready');
        return;
      }

      const [canSettle, reason] = await publicClient.readContract({
        address: CONTRACTS.dvpSettlement,
        abi: DVP_SETTLEMENT_ABI,
        functionName: 'canSettle',
        args: [tradeId as `0x${string}`],
      }) as readonly [boolean, number];

      if (!canSettle) {
        alert(`Trade cannot settle: ${SETTLEMENT_CHECK_LABELS[Number(reason)] ?? 'Unknown reason'}`);
        return;
      }

      writeContract({
        address: CONTRACTS.dvpSettlement,
        abi: DVP_SETTLEMENT_ABI,
        functionName: 'settle',
        args: [tradeId as `0x${string}`],
      }, {
        onSuccess: async (txHash) => {
          await updateTradeStatus(tradeId, { status: 'SETTLED', settledAt: Date.now(), txHash });
          queryClient.invalidateQueries({ queryKey: ['allTrades'] });
        },
      });
    } catch (err) {
      alert(`Settlement failed: ${(err as Error).message}`);
    } finally {
      setSettling(null);
    }
  };

  const handleRefund = async (tradeId: string) => {
    setRefunding(tradeId);
    try {
      writeContract({
        address: CONTRACTS.dvpSettlement,
        abi: DVP_SETTLEMENT_ABI,
        functionName: 'refund',
        args: [tradeId as `0x${string}`],
      }, {
        onSuccess: async (txHash) => {
          await updateTradeStatus(tradeId, { status: 'REFUNDED', txHash });
          queryClient.invalidateQueries({ queryKey: ['allTrades'] });
        },
      });
    } catch (err) {
      alert(`Refund failed: ${(err as Error).message}`);
    } finally {
      setRefunding(null);
    }
  };

  return (
    <section className="bg-white rounded-lg border p-4">
      <h2 className="font-semibold mb-3">Trade Monitor <span className="text-xs text-gray-400">(auto-refresh 5s)</span></h2>
      {trades.length === 0 ? (
        <p className="text-sm text-gray-500">No trades found.</p>
      ) : (
        <div className="overflow-x-auto">
          <table className="w-full text-sm">
            <thead>
              <tr className="text-left text-gray-500 border-b">
                <th className="pb-2">Trade</th>
                <th className="pb-2">Buyer</th>
                <th className="pb-2">Seller</th>
                <th className="pb-2">Amount</th>
                <th className="pb-2">Price</th>
                <th className="pb-2">Status</th>
                <th className="pb-2">Expires</th>
                <th className="pb-2">Tx</th>
                <th className="pb-2"></th>
              </tr>
            </thead>
            <tbody>
              {trades.map(t => (
                <tr key={t.tradeId} className="border-b last:border-0">
                  <td className="py-2 font-mono text-xs">{t.tradeId.slice(0, 10)}…</td>
                  <td><ParticipantDisplay address={t.buyer} /></td>
                  <td><ParticipantDisplay address={t.seller} /></td>
                  <td>{t.assetAmount}</td>
                  <td>{t.stablecoinAmount}</td>
                  <td>
                    <StatusBadge status={t.status} />
                    {isExpired(t) && <span className="ml-1 text-xs text-red-600">(expired)</span>}
                  </td>
                  <td className="text-xs">
                    {t.expiresAt ? new Date(t.expiresAt).toLocaleString() : '—'}
                  </td>
                  <td>{t.txHash ? <EtherscanLink type="tx" value={t.txHash} /> : '—'}</td>
                  <td>
                    {t.status === 'READY_FOR_SETTLEMENT' && !isExpired(t) && (
                      <button
                        onClick={() => handleSettle(t.tradeId)}
                        disabled={settling === t.tradeId}
                        className="bg-purple-600 text-white rounded px-3 py-1 text-xs hover:bg-purple-700 disabled:opacity-50"
                      >
                        {settling === t.tradeId ? 'Settling…' : 'Settle Now'}
                      </button>
                    )}
                    {isExpired(t) && (
                      <button
                        onClick={() => handleRefund(t.tradeId)}
                        disabled={refunding === t.tradeId}
                        className="bg-orange-600 text-white rounded px-3 py-1 text-xs hover:bg-orange-700 disabled:opacity-50"
                      >
                        {refunding === t.tradeId ? 'Refunding…' : 'Refund'}
                      </button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}


/* ── AuditTrail ─────────────────────────────────────────── */

function AuditTrail() {
  const [filters, setFilters] = useState({ tradeId: '', action: '' });

  const params: Record<string, string> = {};
  if (filters.tradeId) params.tradeId = filters.tradeId;
  if (filters.action) params.action = filters.action;

  const { data: records = [] } = useQuery({
    queryKey: ['audit', params],
    queryFn: () => fetchAuditLog(Object.keys(params).length ? params : undefined),
    refetchInterval: 10_000,
  });

  return (
    <section className="bg-white rounded-lg border p-4">
      <h2 className="font-semibold mb-3">Audit Trail</h2>
      <div className="flex gap-2 mb-3">
        <input
          className="border rounded px-3 py-1 text-sm flex-1"
          placeholder="Filter by Trade ID"
          value={filters.tradeId}
          onChange={e => setFilters(f => ({ ...f, tradeId: e.target.value }))}
        />
        <input
          className="border rounded px-3 py-1 text-sm flex-1"
          placeholder="Filter by Action"
          value={filters.action}
          onChange={e => setFilters(f => ({ ...f, action: e.target.value }))}
        />
      </div>
      {records.length === 0 ? (
        <p className="text-sm text-gray-500">No audit records found.</p>
      ) : (
        <div className="overflow-x-auto">
          <table className="w-full text-sm">
            <thead>
              <tr className="text-left text-gray-500 border-b">
                <th className="pb-2">Time</th>
                <th className="pb-2">Trade</th>
                <th className="pb-2">Action</th>
                <th className="pb-2">Tx</th>
              </tr>
            </thead>
            <tbody>
              {records.map(r => (
                <tr key={r.recordId} className="border-b last:border-0">
                  <td className="py-2 text-xs">{new Date(r.timestamp).toLocaleString()}</td>
                  <td className="font-mono text-xs">{r.tradeId?.slice(0, 10)}…</td>
                  <td>{r.action}</td>
                  <td>{r.txHash ? <EtherscanLink type="tx" value={r.txHash} /> : '—'}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}

/* ── AdminDashboard ─────────────────────────────────────── */

export default function AdminDashboard() {
  const { isConnected } = useAccount();

  if (!isConnected) {
    return (
      <div className="text-center py-12">
        <h1 className="text-2xl font-bold mb-2">Admin Dashboard</h1>
        <p className="text-gray-500">Connect your wallet to get started.</p>
      </div>
    );
  }

  return (
    <div>
      <h1 className="text-2xl font-bold mb-4">Admin Dashboard</h1>
      <div className="grid gap-6">
        <ParticipantManagement />
        <TradeMonitor />
        <AuditTrail />
      </div>
    </div>
  );
}
