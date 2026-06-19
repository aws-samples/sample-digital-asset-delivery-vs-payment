import { useState, useCallback, createContext, useContext, type ReactNode } from 'react';

const CLIENT_ID = import.meta.env.VITE_COGNITO_CLIENT_ID ?? '';
const REGION = import.meta.env.VITE_AWS_REGION ?? 'us-east-1';

const TOKEN_KEY = 'clearsettle_id_token';
const REFRESH_KEY = 'clearsettle_refresh_token';
const USER_KEY = 'clearsettle_username';

interface CognitoTokens {
  IdToken: string;
  AccessToken: string;
  RefreshToken: string;
}

async function cognitoAuth(username: string, password: string): Promise<CognitoTokens> {
  const res = await fetch(`https://cognito-idp.${REGION}.amazonaws.com/`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/x-amz-json-1.1',
      'X-Amz-Target': 'AWSCognitoIdentityProviderService.InitiateAuth',
    },
    body: JSON.stringify({
      AuthFlow: 'USER_PASSWORD_AUTH',
      ClientId: CLIENT_ID,
      AuthParameters: { USERNAME: username, PASSWORD: password },
    }),
  });

  const data = await res.json();

  if (data.__type || data.message) {
    throw new Error(data.message ?? 'Authentication failed');
  }
  if (data.ChallengeName === 'NEW_PASSWORD_REQUIRED') {
    throw new Error('Password change required. Ask your admin to set a permanent password.');
  }
  if (!data.AuthenticationResult) {
    throw new Error(data.ChallengeName ? `Auth challenge: ${data.ChallengeName}` : 'Authentication failed');
  }

  return data.AuthenticationResult;
}

export function getStoredToken(): string | null {
  return localStorage.getItem(TOKEN_KEY);
}

// ── Shared context so login/logout state propagates everywhere ──

interface AuthState {
  token: string | null;
  username: string | null;
  isAuthenticated: boolean;
  loading: boolean;
  error: string | null;
  login: (user: string, password: string) => Promise<void>;
  logout: () => void;
}

const AuthContext = createContext<AuthState | null>(null);

export function CognitoAuthProvider({ children }: { children: ReactNode }) {
  const [token, setToken] = useState<string | null>(getStoredToken());
  const [username, setUsername] = useState<string | null>(localStorage.getItem(USER_KEY));
  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const login = useCallback(async (user: string, password: string) => {
    setLoading(true);
    setError(null);
    try {
      const tokens = await cognitoAuth(user, password);
      localStorage.setItem(TOKEN_KEY, tokens.IdToken);
      localStorage.setItem(REFRESH_KEY, tokens.RefreshToken);
      localStorage.setItem(USER_KEY, user);
      setToken(tokens.IdToken);
      setUsername(user);
    } catch (err) {
      setError((err as Error).message);
    } finally {
      setLoading(false);
    }
  }, []);

  const logout = useCallback(() => {
    localStorage.removeItem(TOKEN_KEY);
    localStorage.removeItem(REFRESH_KEY);
    localStorage.removeItem(USER_KEY);
    setToken(null);
    setUsername(null);
  }, []);

  return (
    <AuthContext.Provider value={{ token, username, isAuthenticated: !!token, loading, error, login, logout }}>
      {children}
    </AuthContext.Provider>
  );
}

export function useCognito(): AuthState {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error('useCognito must be used inside CognitoAuthProvider');
  return ctx;
}
