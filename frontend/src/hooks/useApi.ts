import { API_URL } from '../config/contracts';
import { getStoredToken } from './useCognito';

async function apiFetch<T>(path: string, init?: RequestInit): Promise<T> {
  const token = getStoredToken();
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    ...init?.headers as Record<string, string>,
  };
  if (token) {
    headers['Authorization'] = `Bearer ${token}`;
  }

  const res = await fetch(`${API_URL}${path}`, {
    ...init,
    headers,
  });
  if (!res.ok) {
    const body = await res.json().catch(() => ({}));
    throw new Error(body.message ?? body.error ?? `API error ${res.status}`);
  }
  return res.json() as Promise<T>;
}

export interface Trade {
  tradeId: string;
  buyer: string;
  seller: string;
  assetToken: string;
  assetAmount: string;
  stablecoin: string;
  stablecoinAmount: string;
  status: 'PENDING' | 'READY_FOR_SETTLEMENT' | 'SETTLED' | 'REFUNDED';
  buyerDeposited?: boolean;
  sellerDeposited?: boolean;
  createdAt: number;
  expiresAt: number;
  settledAt?: number;
  txHash?: string;
}

export interface Participant {
  participantId: string;
  walletAddress: string;
  name: string;
  role: 'ISSUER' | 'INVESTOR';
  kycStatus: 'PENDING' | 'APPROVED' | 'REJECTED';
  createdAt: number;
}

export interface AuditRecord {
  recordId: string;
  tradeId: string;
  action: string;
  timestamp: number;
  txHash?: string;
}

export function fetchTrades(params?: Record<string, string>): Promise<Trade[]> {
  const qs = params ? '?' + new URLSearchParams(params).toString() : '';
  return apiFetch<{ trades: Trade[] }>(`/trades${qs}`).then(r => r.trades ?? []);
}

export function fetchTrade(tradeId: string): Promise<Trade> {
  return apiFetch<Trade>(`/trades/${tradeId}`);
}

export function fetchParticipants(): Promise<Participant[]> {
  return apiFetch<{ participants: Participant[] }>('/participants').then(r => r.participants ?? []);
}

export function fetchAuditLog(params?: Record<string, string>): Promise<AuditRecord[]> {
  const qs = params ? '?' + new URLSearchParams(params).toString() : '';
  return apiFetch<{ records: AuditRecord[] }>(`/audit${qs}`).then(r => r.records ?? []);
}

export function createTrade(body: Record<string, unknown>): Promise<Trade> {
  return apiFetch<Trade>('/trades', { method: 'POST', body: JSON.stringify(body) });
}

export function updateTradeStatus(tradeId: string, updates: Record<string, unknown>): Promise<Trade> {
  return apiFetch<Trade>(`/trades/${tradeId}`, { method: 'PUT', body: JSON.stringify(updates) });
}

export function approveParticipant(id: string): Promise<void> {
  return apiFetch(`/participants/${id}/approve`, { method: 'PUT' });
}

export function deleteParticipant(walletAddress: string): Promise<void> {
  return apiFetch(`/participants/${walletAddress}`, { method: 'DELETE' });
}

export function updateParticipant(walletAddress: string, body: { name?: string; role?: string }): Promise<Participant> {
  return apiFetch<Participant>(`/participants/${walletAddress}`, { method: 'PUT', body: JSON.stringify(body) });
}

export function createParticipant(body: { walletAddress: string; name: string; role: string }): Promise<Participant> {
  return apiFetch<Participant>('/participants', { method: 'POST', body: JSON.stringify(body) });
}

export function triggerSettlement(tradeId: string): Promise<{ result: string }> {
  return apiFetch('/settle', { method: 'POST', body: JSON.stringify({ tradeId }) });
}

// Listings
export interface Listing {
  listingId: string;
  seller: string;
  assetToken: string;
  assetAmount: string;
  stablecoin: string;
  pricePerUnit: string;
  totalPrice: string;
  description: string;
  status: string;
  createdAt: number;
}

export function fetchListings(): Promise<Listing[]> {
  return apiFetch<{ listings: Listing[] }>('/listings').then(r => r.listings ?? []);
}

export function createListing(body: Record<string, unknown>): Promise<Listing> {
  return apiFetch<Listing>('/listings', { method: 'POST', body: JSON.stringify(body) });
}

export function buyListing(listingId: string, buyer: string): Promise<{ trade: Trade; listing: Listing }> {
  return apiFetch(`/listings/${listingId}/buy`, { method: 'POST', body: JSON.stringify({ listingId, buyer }) });
}

export function deleteListing(listingId: string): Promise<void> {
  return apiFetch(`/listings/${listingId}`, { method: 'DELETE' });
}
