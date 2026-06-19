import { useState } from 'react';
import { Outlet, NavLink, useLocation } from 'react-router-dom';
import { WalletConnect } from './WalletConnect';
import { useCognito } from '../hooks/useCognito';

// Workflow steps for the DvP settlement process
const workflowSteps = [
  {
    step: 1,
    title: 'Onboard Participants',
    description: 'Admin adds buyer/seller and approves KYC',
    detail: 'Wallet added to on-chain allowlist',
    portal: 'Admin',
    path: '/admin',
  },
  {
    step: 2,
    title: 'List Asset for Sale',
    description: 'Seller creates listing with price',
    detail: 'Listing stored in DynamoDB',
    portal: 'Seller',
    path: '/issuer',
  },
  {
    step: 3,
    title: 'Buyer Purchases',
    description: 'Buyer accepts listing',
    detail: 'Trade created on-chain via smart contract',
    portal: 'Buyer',
    path: '/investor',
  },
  {
    step: 4,
    title: 'Buyer Deposits USDC',
    description: 'Approve & deposit stablecoin',
    detail: 'USDC transferred to DVP escrow contract',
    portal: 'Buyer',
    path: '/investor',
  },
  {
    step: 5,
    title: 'Seller Deposits Tokens',
    description: 'Approve & deposit asset tokens',
    detail: 'Tokens transferred to DVP escrow contract',
    portal: 'Seller',
    path: '/issuer',
  },
  {
    step: 6,
    title: 'Atomic Settlement',
    description: 'Admin triggers settlement',
    detail: 'Single tx: USDC→Seller, Tokens→Buyer',
    portal: 'Admin',
    path: '/admin',
  },
];

function WorkflowSidebar() {
  const location = useLocation();
  const [isCollapsed, setIsCollapsed] = useState(false);

  const getStepStatus = (step: typeof workflowSteps[0]) => {
    if (location.pathname === step.path) return 'current';
    return 'pending';
  };

  if (isCollapsed) {
    return (
      <div className="w-10 bg-white border-r flex flex-col items-center py-4">
        <button
          onClick={() => setIsCollapsed(false)}
          className="text-gray-400 hover:text-gray-600 mb-4"
          title="Expand workflow"
        >
          <svg className="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
            <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M13 5l7 7-7 7M5 5l7 7-7 7" />
          </svg>
        </button>
        {workflowSteps.map((step) => (
          <div
            key={step.step}
            className={`w-6 h-6 rounded-full flex items-center justify-center text-xs font-medium mb-2 ${
              getStepStatus(step) === 'current'
                ? 'bg-blue-600 text-white'
                : 'bg-gray-200 text-gray-600'
            }`}
            title={step.title}
          >
            {step.step}
          </div>
        ))}
      </div>
    );
  }

  return (
    <div className="w-72 bg-white border-r flex flex-col">
      <div className="p-4 border-b flex items-center justify-between">
        <div>
          <h2 className="font-semibold text-sm">DvP Settlement Flow</h2>
          <p className="text-xs text-gray-500">End-to-end workflow</p>
        </div>
        <button
          onClick={() => setIsCollapsed(true)}
          className="text-gray-400 hover:text-gray-600"
          title="Collapse"
        >
          <svg className="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24">
            <path strokeLinecap="round" strokeLinejoin="round" strokeWidth={2} d="M11 19l-7-7 7-7m8 14l-7-7 7-7" />
          </svg>
        </button>
      </div>
      <div className="flex-1 overflow-y-auto p-3">
        {workflowSteps.map((step, index) => {
          const status = getStepStatus(step);
          const isLast = index === workflowSteps.length - 1;
          
          return (
            <div key={step.step} className="relative">
              {/* Connector line */}
              {!isLast && (
                <div className="absolute left-4 top-8 w-0.5 h-full bg-gray-200" />
              )}
              
              <div className={`relative flex gap-3 pb-4 ${status === 'current' ? 'opacity-100' : 'opacity-70'}`}>
                {/* Step number */}
                <div
                  className={`w-8 h-8 rounded-full flex items-center justify-center text-xs font-bold flex-shrink-0 z-10 ${
                    status === 'current'
                      ? 'bg-blue-600 text-white ring-2 ring-blue-200'
                      : 'bg-gray-200 text-gray-600'
                  }`}
                >
                  {step.step}
                </div>
                
                {/* Step content */}
                <div className="flex-1 min-w-0">
                  <div className="flex items-center gap-2">
                    <span className="font-medium text-sm text-gray-900">{step.title}</span>
                    <span className={`text-xs px-1.5 py-0.5 rounded ${
                      step.portal === 'Admin' ? 'bg-purple-100 text-purple-700' :
                      step.portal === 'Seller' ? 'bg-green-100 text-green-700' :
                      'bg-blue-100 text-blue-700'
                    }`}>
                      {step.portal}
                    </span>
                  </div>
                  <p className="text-xs text-gray-600 mt-0.5">{step.description}</p>
                  <p className="text-xs text-gray-400 mt-0.5 italic">{step.detail}</p>
                </div>
              </div>
            </div>
          );
        })}
      </div>
      
      {/* Legend */}
      <div className="p-3 border-t bg-gray-50">
        <p className="text-xs font-medium text-gray-500 mb-2">Architecture</p>
        <div className="flex flex-wrap gap-2 text-xs">
          <span className="flex items-center gap-1">
            <span className="w-2 h-2 rounded-full bg-orange-400"></span>
            AWS
          </span>
          <span className="flex items-center gap-1">
            <span className="w-2 h-2 rounded-full bg-blue-400"></span>
            Blockchain
          </span>
          <span className="flex items-center gap-1">
            <span className="w-2 h-2 rounded-full bg-green-400"></span>
            Wallet
          </span>
        </div>
      </div>
    </div>
  );
}

const linkClass = ({ isActive }: { isActive: boolean }) =>
  `px-3 py-1 rounded text-sm ${isActive ? 'bg-blue-600 text-white' : 'text-gray-700 hover:bg-gray-100'}`;

function LoginForm() {
  const { login, loading, error } = useCognito();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    try {
      await login(email, password);
    } catch {
      // error is set in the hook
    }
  };

  return (
    <div className="min-h-screen bg-gray-50 flex items-center justify-center">
      <div className="bg-white rounded-lg border p-8 w-full max-w-sm">
        <h1 className="text-xl font-bold mb-1">ClearSettle</h1>
        <p className="text-sm text-gray-500 mb-6">Sign in to continue</p>
        <form onSubmit={handleSubmit} className="flex flex-col gap-3">
          <input
            className="border rounded px-3 py-2 text-sm"
            type="text"
            placeholder="Username"
            value={email}
            onChange={e => setEmail(e.target.value)}
            required
          />
          <input
            className="border rounded px-3 py-2 text-sm"
            type="password"
            placeholder="Password"
            value={password}
            onChange={e => setPassword(e.target.value)}
            required
          />
          <button
            type="submit"
            disabled={loading}
            className="bg-blue-600 text-white rounded px-4 py-2 text-sm hover:bg-blue-700 disabled:opacity-50"
          >
            {loading ? 'Signing in…' : 'Sign In'}
          </button>
        </form>
        {error && <p className="text-red-600 text-sm mt-3">{error}</p>}
      </div>
    </div>
  );
}

export function Layout() {
  const { isAuthenticated, username, logout } = useCognito();

  if (!isAuthenticated) {
    return <LoginForm />;
  }

  return (
    <div className="min-h-screen bg-gray-50 flex flex-col">
      <header className="bg-white border-b px-4 py-3 flex items-center justify-between">
        <div className="flex items-center gap-6">
          <div className="flex items-center gap-2">
            <img src="/logo.svg" alt="ClearSettle" className="h-8" />
            <span className="text-xs text-gray-400 hidden sm:inline">DvP Settlement Accelerator</span>
          </div>
          <nav className="flex gap-2">
            <NavLink to="/issuer" className={linkClass}>Seller</NavLink>
            <NavLink to="/investor" className={linkClass}>Buyer</NavLink>
            <NavLink to="/admin" className={linkClass}>Admin</NavLink>
          </nav>
        </div>
        <div className="flex items-center gap-3">
          <span className="text-xs text-gray-500">{username}</span>
          <button
            onClick={logout}
            className="text-xs text-red-600 hover:underline"
          >
            Sign out
          </button>
          <WalletConnect />
        </div>
      </header>
      <div className="flex flex-1 overflow-hidden">
        <WorkflowSidebar />
        <main className="flex-1 overflow-y-auto p-6">
          <div className="max-w-5xl mx-auto">
            <Outlet />
          </div>
        </main>
      </div>
    </div>
  );
}
