import { useQueryClient } from '@tanstack/react-query';
import { useWatchContractEvent } from 'wagmi';
import { CONTRACTS, DVP_SETTLEMENT_ABI } from '../config/contracts';

/**
 * Watches DvPSettlement contract events and invalidates relevant React Query caches
 * so the UI updates immediately when on-chain state changes.
 */
export function useContractEvents() {
  const queryClient = useQueryClient();

  const invalidateTrades = () => {
    queryClient.invalidateQueries({ queryKey: ['allTrades'] });
    queryClient.invalidateQueries({ queryKey: ['issuerPendingTrades'] });
    queryClient.invalidateQueries({ queryKey: ['issuerSettled'] });
    queryClient.invalidateQueries({ queryKey: ['investorTrades'] });
    queryClient.invalidateQueries({ queryKey: ['investorSettled'] });
    queryClient.invalidateQueries({ queryKey: ['audit'] });
  };

  // TradeCreated event
  useWatchContractEvent({
    address: CONTRACTS.dvpSettlement,
    abi: DVP_SETTLEMENT_ABI,
    eventName: 'TradeCreated',
    onLogs: () => invalidateTrades(),
  });

  // DepositReceived event
  useWatchContractEvent({
    address: CONTRACTS.dvpSettlement,
    abi: DVP_SETTLEMENT_ABI,
    eventName: 'DepositReceived',
    onLogs: () => invalidateTrades(),
  });

  // Settled event
  useWatchContractEvent({
    address: CONTRACTS.dvpSettlement,
    abi: DVP_SETTLEMENT_ABI,
    eventName: 'Settled',
    onLogs: () => invalidateTrades(),
  });

  // Refunded event
  useWatchContractEvent({
    address: CONTRACTS.dvpSettlement,
    abi: DVP_SETTLEMENT_ABI,
    eventName: 'Refunded',
    onLogs: () => invalidateTrades(),
  });
}
