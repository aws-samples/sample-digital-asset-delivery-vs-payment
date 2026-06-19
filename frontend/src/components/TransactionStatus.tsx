import { useWaitForTransactionReceipt } from 'wagmi';
import { EtherscanLink } from './EtherscanLink';

interface Props {
  hash?: `0x${string}`;
}

export function TransactionStatus({ hash }: Props) {
  const { isLoading, isSuccess, isError } = useWaitForTransactionReceipt({ hash });

  if (!hash) return null;

  return (
    <div className="mt-2 text-sm">
      {isLoading && <p className="text-yellow-600">⏳ Transaction pending…</p>}
      {isSuccess && (
        <p className="text-green-600">
          ✅ Confirmed — <EtherscanLink type="tx" value={hash} />
        </p>
      )}
      {isError && <p className="text-red-600">❌ Transaction failed</p>}
    </div>
  );
}
