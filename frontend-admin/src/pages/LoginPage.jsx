import { useEffect, useState } from 'react';
import toast from 'react-hot-toast';
import { useNavigate } from 'react-router-dom';

import { api, errorMessage, setToken } from '../lib/api.js';

export default function LoginPage() {
  const navigate = useNavigate();
  const [phone, setPhone] = useState('');
  const [password, setPassword] = useState('');
  const [loading, setLoading] = useState(false);
  // Test users, offered only by a development backend. A production backend
  // answers 404, so the list stays empty and nothing extra is shown.
  const [devUsers, setDevUsers] = useState([]);

  useEffect(() => {
    api
      .get('/api/auth/dev-login/')
      .then((res) => setDevUsers(res.data.users))
      .catch(() => {});
  }, []);

  async function handleDevLogin(key) {
    setLoading(true);
    try {
      const { data } = await api.post('/api/auth/dev-login/', { key });
      setToken(data.token);
      navigate('/dashboard', { replace: true });
    } catch (err) {
      toast.error(errorMessage(err));
    } finally {
      setLoading(false);
    }
  }

  async function handleSubmit(e) {
    e.preventDefault();
    setLoading(true);
    try {
      const { data } = await api.post('/api/auth/login/', {
        phone_number: phone.trim(),
        password,
      });
      setToken(data.token);
      // Fetch role now so the guard's decision is instant; the guard
      // re-checks on every protected route anyway.
      await api.get('/api/auth/me/');
      navigate('/dashboard', { replace: true });
    } catch (err) {
      toast.error(errorMessage(err));
    } finally {
      setLoading(false);
    }
  }

  return (
    <div className="flex min-h-screen flex-col items-center justify-center gap-4 bg-gray-100 p-4">
      <form
        onSubmit={handleSubmit}
        className="w-full max-w-sm rounded-2xl bg-white p-8 shadow-lg"
      >
        <img
          src="/logo.png"
          alt="KIBASUMBA"
          className="mx-auto mb-8 h-32 w-auto"
        />

        <label className="mb-1 block text-sm font-medium text-gray-700">
          Nimero ya telefoni / Phone number
        </label>
        <input
          type="tel"
          value={phone}
          onChange={(e) => setPhone(e.target.value)}
          placeholder="07XXXXXXXX"
          className="mb-4 w-full rounded-lg border border-gray-300 px-4 py-2.5 focus:border-teal-500 focus:outline-none focus:ring-2 focus:ring-teal-200"
          required
        />

        <label className="mb-1 block text-sm font-medium text-gray-700">
          Ijambo ry'ibanga / Password
        </label>
        <input
          type="password"
          value={password}
          onChange={(e) => setPassword(e.target.value)}
          className="mb-6 w-full rounded-lg border border-gray-300 px-4 py-2.5 focus:border-teal-500 focus:outline-none focus:ring-2 focus:ring-teal-200"
          required
        />

        <button
          type="submit"
          disabled={loading}
          className="w-full rounded-lg bg-teal-600 py-2.5 font-semibold text-white transition hover:bg-teal-700 disabled:opacity-60"
        >
          {loading ? 'Tegereza...' : 'Injira / Login'}
        </button>
      </form>

      {devUsers.length > 0 && (
        <div className="w-full max-w-sm rounded-2xl border-2 border-dashed border-amber-400 bg-amber-50 p-5">
          <p className="mb-3 text-center text-sm font-semibold text-amber-800">
            Test users (development only)
          </p>
          <div className="space-y-2">
            {devUsers
              .filter((u) => u.role !== 'woman')
              .map((u) => (
                <button
                  key={u.key}
                  type="button"
                  disabled={loading}
                  onClick={() => handleDevLogin(u.key)}
                  className="w-full rounded-lg border border-amber-400 bg-white py-2 text-sm font-medium text-amber-900 transition hover:bg-amber-100 disabled:opacity-60"
                >
                  {u.label} · {u.phone_number}
                </button>
              ))}
          </div>
          <p className="mt-3 text-xs text-amber-800">
            Search these mothers after logging in:{' '}
            {devUsers
              .filter((u) => u.role === 'woman')
              .map((u) => `${u.phone_number} (${u.label})`)
              .join(', ')}
          </p>
        </div>
      )}
    </div>
  );
}
