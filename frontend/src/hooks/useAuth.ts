import { useAccount } from 'wagmi';
import { useQuery } from '@tanstack/react-query';
import { API_URL } from '../config/contracts';

export type UserRole = 'ADMIN' | 'ISSUER' | 'INVESTOR' | null;

interface RoleResponse {
  role: UserRole;
  participantId?: string;
}

async function fetchRole(address: string): Promise<RoleResponse> {
  try {
    const res = await fetch(`${API_URL}/participants?walletAddress=${address}`);
    if (!res.ok) return { role: null };
    const data = await res.json();
    // API may return array or single object
    const participant = Array.isArray(data) ? data[0] : data;
    if (!participant) return { role: null };
    // Admin is determined by role field or a dedicated admin flag
    if (participant.role === 'ADMIN') return { role: 'ADMIN', participantId: participant.participantId };
    if (participant.role === 'ISSUER') return { role: 'ISSUER', participantId: participant.participantId };
    if (participant.role === 'INVESTOR') return { role: 'INVESTOR', participantId: participant.participantId };
    return { role: null };
  } catch {
    return { role: null };
  }
}

export function useAuth() {
  const { address, isConnected } = useAccount();

  const { data, isLoading } = useQuery({
    queryKey: ['userRole', address],
    queryFn: () => fetchRole(address!),
    enabled: isConnected && !!address,
    staleTime: 30_000,
  });

  return {
    address,
    isConnected,
    role: data?.role ?? null,
    participantId: data?.participantId,
    isLoading,
    isAdmin: data?.role === 'ADMIN',
    isIssuer: data?.role === 'ISSUER',
    isInvestor: data?.role === 'INVESTOR',
  };
}
