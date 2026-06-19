const COLORS: Record<string, string> = {
  PENDING: 'bg-yellow-100 text-yellow-800',
  READY_FOR_SETTLEMENT: 'bg-blue-100 text-blue-800',
  SETTLED: 'bg-green-100 text-green-800',
  REFUNDED: 'bg-gray-100 text-gray-800',
  APPROVED: 'bg-green-100 text-green-800',
  REJECTED: 'bg-red-100 text-red-800',
};

interface Props {
  status: string;
}

export function StatusBadge({ status }: Props) {
  const color = COLORS[status] ?? 'bg-gray-100 text-gray-800';
  return (
    <span className={`inline-block rounded-full px-2 py-0.5 text-xs font-medium ${color}`}>
      {status.replace(/_/g, ' ')}
    </span>
  );
}
