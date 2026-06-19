import { Component, type ReactNode } from 'react';
import { BrowserRouter, Routes, Route, Navigate } from 'react-router-dom';
import { Layout } from './components/Layout';
import IssuerPortal from './pages/IssuerPortal';
import InvestorPortal from './pages/InvestorPortal';
import AdminDashboard from './pages/AdminDashboard';

// Error boundary to catch and display runtime errors instead of blank screen
class ErrorBoundary extends Component<{ children: ReactNode }, { error: Error | null }> {
  state = { error: null as Error | null };
  static getDerivedStateFromError(error: Error) { return { error }; }
  render() {
    if (this.state.error) {
      return (
        <div className="p-8">
          <h1 className="text-red-600 font-bold text-lg mb-2">Something went wrong</h1>
          <pre className="text-sm bg-red-50 p-4 rounded overflow-auto">{this.state.error.message}</pre>
          <button onClick={() => { this.setState({ error: null }); window.location.reload(); }}
            className="mt-4 bg-blue-600 text-white rounded px-4 py-2 text-sm">Reload</button>
        </div>
      );
    }
    return this.props.children;
  }
}

export default function App() {
  return (
    <ErrorBoundary>
      <BrowserRouter>
        <Routes>
          <Route element={<Layout />}>
            <Route path="/issuer" element={<IssuerPortal />} />
            <Route path="/investor" element={<InvestorPortal />} />
            <Route path="/admin" element={<AdminDashboard />} />
            <Route path="*" element={<Navigate to="/admin" replace />} />
          </Route>
        </Routes>
      </BrowserRouter>
    </ErrorBoundary>
  );
}
