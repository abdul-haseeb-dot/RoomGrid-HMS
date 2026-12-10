import React, { useEffect, useState } from 'react';
import { api } from '../services/api';
import { AuditLog, EmployeePublic } from '../types/hms';

export const AuditStaffPage: React.FC = () => {
  const [logs, setLogs] = useState<AuditLog[]>([]);
  const [staff, setStaff] = useState<EmployeePublic[]>([]);

  const loadData = async () => {
    const [a, s] = await Promise.all([api.getAuditLogs(), api.getStaff()]);
    setLogs(a);
    setStaff(s);
  };

  useEffect(() => {
    loadData();
  }, []);

  const handleDeactivate = async (id: number) => {
    await api.deactivateStaff(id);
    await loadData();
  };

  return (
    <div className="space-y-6">
      <div className="bg-white border border-slate-200 rounded-lg overflow-hidden">
        <div className="px-5 py-4 border-b border-slate-200 flex items-center justify-between">
          <h2 className="text-sm font-semibold text-slate-900">Immutable Audit Log (BR16)</h2>
          <span className="text-xs text-slate-500">Read-only · protected by trg_protect_audit_log</span>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-sm text-left">
            <thead className="bg-slate-50 text-xs text-slate-500 border-b border-slate-200">
              <tr>
                <th className="px-4 py-2.5 font-medium">Log #</th>
                <th className="px-4 py-2.5 font-medium">Action</th>
                <th className="px-4 py-2.5 font-medium">Table</th>
                <th className="px-4 py-2.5 font-medium">Record</th>
                <th className="px-4 py-2.5 font-medium">Employee</th>
                <th className="px-4 py-2.5 font-medium">Details</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {logs.map((l) => (
                <tr key={l.log_id} className="hover:bg-slate-50">
                  <td className="px-4 py-2.5 text-slate-500">#{l.log_id}</td>
                  <td className="px-4 py-2.5 font-medium">{l.action_type}</td>
                  <td className="px-4 py-2.5 font-mono text-xs">{l.table_name}</td>
                  <td className="px-4 py-2.5 font-mono text-xs">{l.record_id}</td>
                  <td className="px-4 py-2.5 text-slate-600">{l.employee_name || 'System / Online'}</td>
                  <td className="px-4 py-2.5 text-xs text-slate-600 max-w-md truncate">{l.details}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </div>

      <div className="bg-white border border-slate-200 rounded-lg overflow-hidden">
        <div className="px-5 py-4 border-b border-slate-200 flex items-center justify-between">
          <h2 className="text-sm font-semibold text-slate-900">Staff Directory (v_employee_public — BR2, BR3)</h2>
          <span className="text-xs text-slate-500">CNIC, salary & password_hash hidden</span>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-sm text-left">
            <thead className="bg-slate-50 text-xs text-slate-500 border-b border-slate-200">
              <tr>
                <th className="px-4 py-2.5 font-medium">Name</th>
                <th className="px-4 py-2.5 font-medium">Role</th>
                <th className="px-4 py-2.5 font-medium">Department</th>
                <th className="px-4 py-2.5 font-medium">Username</th>
                <th className="px-4 py-2.5 font-medium">Status</th>
                <th className="px-4 py-2.5 font-medium">Action</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {staff.map((s) => (
                <tr key={s.employee_id} className="hover:bg-slate-50">
                  <td className="px-4 py-2.5 font-medium">{s.full_name}</td>
                  <td className="px-4 py-2.5 text-slate-600">{s.role_name}</td>
                  <td className="px-4 py-2.5 text-slate-600">{s.department_name}</td>
                  <td className="px-4 py-2.5 font-mono text-xs text-slate-600">{s.username}</td>
                  <td className="px-4 py-2.5">
                    <span className={`text-xs ${s.is_active ? 'text-emerald-700' : 'text-slate-400'}`}>
                      {s.is_active ? 'Active' : 'Deactivated'}
                    </span>
                  </td>
                  <td className="px-4 py-2.5">
                    {s.is_active && (
                      <button
                        onClick={() => handleDeactivate(s.employee_id)}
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
