import React, { useEffect, useState } from 'react';
import { api } from '../services/api';
import { GuestPublic } from '../types/hms';

export const GuestsPage: React.FC = () => {
  const [guests, setGuests] = useState<GuestPublic[]>([]);
  const [fullName, setFullName] = useState('');
  const [idType, setIdType] = useState<'CNIC' | 'Passport'>('CNIC');
  const [idNumber, setIdNumber] = useState('');
  const [phone, setPhone] = useState('');
  const [email, setEmail] = useState('');
  const [error, setError] = useState<string | null>(null);

  const loadGuests = async () => {
    setGuests(await api.getGuests());
  };

  useEffect(() => {
    loadGuests();
  }, []);

  const handleCreate = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    try {
      await api.createGuest({ full_name: fullName, id_type: idType, id_number: idNumber, phone, email });
      setFullName('');
      setIdNumber('');
      setPhone('');
      setEmail('');
      await loadGuests();
    } catch (err) {
      setError((err as Error).message);
    }
  };

  const handleDeactivate = async (id: number) => {
    await api.deactivateGuest(id);
    await loadGuests();
  };

  return (
    <div className="space-y-6">
      <form onSubmit={handleCreate} className="bg-white border border-slate-200 rounded-lg p-5 space-y-4">
        <div className="flex items-center justify-between">
          <h2 className="text-sm font-semibold text-slate-900">Register Guest (BR1: Unique ID Type + Number)</h2>
          <span className="text-xs text-slate-500">Directory uses masked view v_guest_public (BR2)</span>
        </div>
        <div className="grid grid-cols-1 md:grid-cols-5 gap-3">
          <input
            required
            placeholder="Full Name"
            value={fullName}
            onChange={(e) => setFullName(e.target.value)}
            className="text-sm border border-slate-200 rounded-md px-3 py-1.5"
          />
          <select
            value={idType}
            onChange={(e) => setIdType(e.target.value as 'CNIC' | 'Passport')}
            className="text-sm border border-slate-200 rounded-md px-3 py-1.5 bg-white"
          >
            <option value="CNIC">CNIC</option>
            <option value="Passport">Passport</option>
          </select>
          <input
            required
            placeholder="ID Number"
            value={idNumber}
            onChange={(e) => setIdNumber(e.target.value)}
            className="text-sm border border-slate-200 rounded-md px-3 py-1.5"
          />
          <input
            required
            placeholder="Phone"
            value={phone}
            onChange={(e) => setPhone(e.target.value)}
            className="text-sm border border-slate-200 rounded-md px-3 py-1.5"
          />
          <input
            placeholder="Email (optional)"
            value={email}
            onChange={(e) => setEmail(e.target.value)}
            className="text-sm border border-slate-200 rounded-md px-3 py-1.5"
          />
        </div>
        {error && <div className="text-xs text-rose-700">{error}</div>}
        <button type="submit" className="px-4 py-2 rounded-md bg-slate-900 text-white text-sm font-medium">
          Add Guest
        </button>
      </form>

      <div className="bg-white border border-slate-200 rounded-lg overflow-hidden">
        <div className="overflow-x-auto">
          <table className="w-full text-sm text-left">
            <thead className="bg-slate-50 text-xs text-slate-500 border-b border-slate-200">
              <tr>
                <th className="px-4 py-2.5 font-medium">Guest</th>
                <th className="px-4 py-2.5 font-medium">ID Type</th>
                <th className="px-4 py-2.5 font-medium">Masked ID</th>
                <th className="px-4 py-2.5 font-medium">Phone</th>
                <th className="px-4 py-2.5 font-medium">Loyalty</th>
                <th className="px-4 py-2.5 font-medium">Status</th>
                <th className="px-4 py-2.5 font-medium">Action</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {guests.map((g) => (
                <tr key={g.guest_id} className="hover:bg-slate-50">
                  <td className="px-4 py-2.5 font-medium">{g.full_name}</td>
                  <td className="px-4 py-2.5 text-slate-600">{g.id_type}</td>
                  <td className="px-4 py-2.5 font-mono text-xs text-slate-600">{g.masked_id_number}</td>
                  <td className="px-4 py-2.5 text-slate-600">{g.phone}</td>
                  <td className="px-4 py-2.5 text-slate-600">{g.loyalty_status}</td>
                  <td className="px-4 py-2.5">
                    <span className={`text-xs ${g.is_active ? 'text-emerald-700' : 'text-slate-400'}`}>
                      {g.is_active ? 'Active' : 'Deactivated'}
                    </span>
                  </td>
                  <td className="px-4 py-2.5">
                    {g.is_active && (
                      <button
                        onClick={() => handleDeactivate(g.guest_id)}
                        className="text-xs text-rose-700 underline"
                      >
                        Deactivate
                      </button>
                    )}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>
    </div>
  );
};
