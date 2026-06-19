const BASE = 'https://sepolia.etherscan.io';

interface Props {
  type: 'tx' | 'address' | 'token';
  value: string;
  label?: string;
}

export function EtherscanLink({ type, value, label }: Props) {
  const href = `${BASE}/${type}/${value}`;
  const display = label ?? `${value.slice(0, 6)}…${value.slice(-4)}`;

  return (
    <a
      href={href}
      target="_blank"
      rel="noopener noreferrer"
      className="text-blue-600 hover:underline"
    >
      {display}
    </a>
  );
}
