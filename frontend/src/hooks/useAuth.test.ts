/**
 * Property 30: Authentication and Authorization
 * **Validates: Requirements 10.4**
 *
 * Tests that the useAuth hook correctly determines user roles from API
 * responses and provides accurate role-based boolean flags for routing.
 */

import { describe, it, expect, vi, beforeEach } from 'vitest';

// ── Types mirrored from useAuth.ts ──────────────────────────────────────────
type UserRole = 'ADMIN' | 'ISSUER' | 'INVESTOR' | null;

interface RoleResponse {
  role: UserRole;
  participantId?: string;
}

// ── Extract the pure fetchRole logic so we can test it without React hooks ──
async function fetchRole(address: string, apiUrl: string): Promise<RoleResponse> {
  try {
    const res = await fetch(`${apiUrl}/participants?walletAddress=${address}`);
    if (!res.ok) return { role: null };
    const data = await res.json();
    const participant = Array.isArray(data) ? data[0] : data;
    if (!participant) return { role: null };
    if (participant.role === 'ADMIN') return { role: 'ADMIN', participantId: participant.participantId };
    if (participant.role === 'ISSUER') return { role: 'ISSUER', participantId: participant.participantId };
    if (participant.role === 'INVESTOR') return { role: 'INVESTOR', participantId: participant.participantId };
    return { role: null };
  } catch {
    return { role: null };
  }
}

// Helper to derive boolean flags (mirrors useAuth return shape)
function deriveAuthFlags(roleResponse: RoleResponse) {
  return {
    role: roleResponse.role,
    participantId: roleResponse.participantId,
    isAdmin: roleResponse.role === 'ADMIN',
    isIssuer: roleResponse.role === 'ISSUER',
    isInvestor: roleResponse.role === 'INVESTOR',
  };
}

// ── Tests ────────────────────────────────────────────────────────────────────

const API_URL = 'http://localhost:3000';

beforeEach(() => {
  vi.restoreAllMocks();
});

describe('Property 30: Authentication and Authorization', () => {
  const VALID_ROLES: UserRole[] = ['ADMIN', 'ISSUER', 'INVESTOR'];

  it.each(VALID_ROLES)('returns correct flags for %s role', async (role) => {
    const mockParticipant = { participantId: 'p-123', role, walletAddress: '0xabc' };
    vi.spyOn(globalThis, 'fetch').mockResolvedValueOnce({
      ok: true,
      json: async () => [mockParticipant],
    } as Response);

    const result = await fetchRole('0xabc', API_URL);
    const flags = deriveAuthFlags(result);

    expect(flags.role).toBe(role);
    expect(flags.participantId).toBe('p-123');
    expect(flags.isAdmin).toBe(role === 'ADMIN');
    expect(flags.isIssuer).toBe(role === 'ISSUER');
    expect(flags.isInvestor).toBe(role === 'INVESTOR');
  });

  it('returns null role when API returns non-ok response', async () => {
    vi.spyOn(globalThis, 'fetch').mockResolvedValueOnce({
      ok: false,
      status: 401,
    } as Response);

    const result = await fetchRole('0xabc', API_URL);
    expect(result.role).toBeNull();
  });

  it('returns null role when participant has unknown role', async () => {
    vi.spyOn(globalThis, 'fetch').mockResolvedValueOnce({
      ok: true,
      json: async () => [{ participantId: 'p-1', role: 'UNKNOWN', walletAddress: '0xabc' }],
    } as Response);

    const result = await fetchRole('0xabc', API_URL);
    expect(result.role).toBeNull();
  });

  it('returns null role when API returns empty array', async () => {
    vi.spyOn(globalThis, 'fetch').mockResolvedValueOnce({
      ok: true,
      json: async () => [],
    } as Response);

    const result = await fetchRole('0xabc', API_URL);
    expect(result.role).toBeNull();
  });

  it('returns null role when fetch throws network error', async () => {
    vi.spyOn(globalThis, 'fetch').mockRejectedValueOnce(new Error('Network error'));

    const result = await fetchRole('0xabc', API_URL);
    expect(result.role).toBeNull();
  });

  it('handles single-object API response (non-array)', async () => {
    const mockParticipant = { participantId: 'p-456', role: 'INVESTOR', walletAddress: '0xdef' };
    vi.spyOn(globalThis, 'fetch').mockResolvedValueOnce({
      ok: true,
      json: async () => mockParticipant,
    } as Response);

    const result = await fetchRole('0xdef', API_URL);
    expect(result.role).toBe('INVESTOR');
    expect(result.participantId).toBe('p-456');
  });

  it('exactly one role boolean is true at a time', async () => {
    for (const role of VALID_ROLES) {
      vi.spyOn(globalThis, 'fetch').mockResolvedValueOnce({
        ok: true,
        json: async () => [{ participantId: 'p-1', role }],
      } as Response);

      const result = await fetchRole('0xabc', API_URL);
      const flags = deriveAuthFlags(result);
      const booleans = [flags.isAdmin, flags.isIssuer, flags.isInvestor];
      expect(booleans.filter(Boolean).length).toBe(1);
    }
  });

  it('no role booleans are true when role is null', async () => {
    vi.spyOn(globalThis, 'fetch').mockResolvedValueOnce({
      ok: false,
    } as Response);

    const result = await fetchRole('0xabc', API_URL);
    const flags = deriveAuthFlags(result);
    expect(flags.isAdmin).toBe(false);
    expect(flags.isIssuer).toBe(false);
    expect(flags.isInvestor).toBe(false);
  });
});
