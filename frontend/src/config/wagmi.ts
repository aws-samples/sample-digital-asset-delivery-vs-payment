import { getDefaultConfig } from '@rainbow-me/rainbowkit';
import { sepolia } from 'wagmi/chains';

const projectId = import.meta.env.VITE_WALLETCONNECT_PROJECT_ID ?? 'clearsettle-dev';

export const wagmiConfig = getDefaultConfig({
  appName: 'ClearSettle',
  projectId,
  chains: [sepolia],
  ssr: false,
});
