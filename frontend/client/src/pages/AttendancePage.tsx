import React, { useEffect, useState } from 'react';
import { api } from '../services/api';
import { AttendanceLog, AttendanceSummary, EmployeePublic } from '../types/hms';

interface Props {
  currentUser: EmployeePublic;
}

export const AttendancePage: React.FC<Props> = ({ currentUser }) => {
  const [now, setNow] = useState(new Date());
  const [summary, setSummary] = useState<AttendanceSummary>({
    total_employees: 0,
    present_today: 0,
    late_today: 0,
    absent_today: 0,
  });
  const [logs, setLogs] = useState<AttendanceLog[]>([]);
  const [statusFilter, setStatusFilter] = useState<string>('All');
  const [message, setMessage] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const today = now.toLocaleDateString('en-CA');

  const loadData = async () => {
    const res = await api.getAttendance({
      status: statusFilter === 'All' ? undefined : statusFilter,
    });
    setSummary(res.summary);
    setLogs(res.logs);
  };

  useEffect(() => {
    const timer = setInterval(() => setNow(new Date()), 1000);
    return () => clearInterval(timer);
  }, []);

  useEffect(() => {
    loadData();
  }, [statusFilter]);

  const myTodayLog = logs.find(
    (l) => l.employee_id === currentUser.employee_id && l.work_date.slice(0, 10) === today
  );

  const handleClockIn = async () => {
    setError(null);
    setMessage(null);
    try {
      const rec = await api.clockIn(currentUser.employee_id);
      setMessage(`Clocked in for ${rec.shift_type} shift (${rec.status}).`);
      await loadData();
    } catch (err) {
      setError((err as Error).message);
    }
  };

  const handleClockOut = async () => {
    setError(null);
    setMessage(null);
    try {
      await api.clockOut(currentUser.employee_id);
      setMessage('Clocked out successfully.');
      await loadData();
    } catch (err) {
      setError((err as Error).message);
    }
  };

  const statusBadge = (status: string) => {
    if (status === 'Present') return 'bg-emerald-50 text-emerald-700 border-emerald-200';
    if (status === 'Late') return 'bg-amber-50 text-amber-700 border-amber-200';
    return 'bg-rose-50 text-rose-700 border-rose-200';
  };

  return (
    <div className="space-y-6">
      {/* Employee Quick Action Portal */}
      <div className="bg-white border border-slate-200 rounded-lg p-6 flex flex-col md:flex-row md:items-center md:justify-between gap-4">
        <div>
          <div className="text-xs font-medium uppercase tracking-wider text-slate-400">
            Employee Attendance Portal · Shifts: 07:00 / 15:00 / 23:00
          </div>
          <div className="text-3xl font-semibold text-slate-900 mt-1 tabular-nums">
            {now.toLocaleTimeString()}
          </div>
          <div className="text-xs text-slate-500 mt-1">
            {now.toDateString()} · Status & shift are automatically inferred on Clock In
          </div>
        </div>

        <div className="flex items-center gap-3">
          {myTodayLog && (
            <span
              className={`px-3 py-1 rounded-full text-xs font-medium border ${statusBadge(
                myTodayLog.status
              )}`}
            >
              Today: {myTodayLog.status} ({myTodayLog.shift_type})
            </span>
          )}
          <button
            onClick={handleClockIn}
            disabled={Boolean(myTodayLog)}
            className="px-4 py-2 rounded-md bg-slate-900 text-white text-sm font-medium hover:bg-slate-800 disabled:opacity-40 disabled:cursor-not-allowed"
          >
            Clock In
          </button>
          <button
            onClick={handleClockOut}
            disabled={!myTodayLog || !myTodayLog.clock_in || Boolean(myTodayLog.clock_out)}
            className="px-4 py-2 rounded-md border border-slate-300 bg-white text-slate-800 text-sm font-medium hover:bg-slate-50 disabled:opacity-40 disabled:cursor-not-allowed"
          >
            Clock Out
          </button>
        </div>
      </div>

      {message && (
        <div className="p-3 rounded-md bg-emerald-50 border border-emerald-200 text-xs text-emerald-800">
          {message}
        </div>
      )}
      {error && (
        <div className="p-3 rounded-md bg-rose-50 border border-rose-200 text-xs text-rose-800">
          {error}
        </div>
      )}

      {/* Admin Summary Cards (matching attendance.status CHECK values) */}
      <div className="grid grid-cols-2 lg:grid-cols-4 gap-4">
        <div className="bg-white border border-slate-200 rounded-lg p-4">
          <div className="text-xs text-slate-500">Total Employees</div>
          <div className="text-2xl font-semibold text-slate-900 mt-1">{summary.total_employees}</div>
        </div>
        <div className="bg-white border border-slate-200 rounded-lg p-4">
          <div className="text-xs text-slate-500">Present Today</div>
          <div className="text-2xl font-semibold text-emerald-700 mt-1">{summary.present_today}</div>
        </div>
        <div className="bg-white border border-slate-200 rounded-lg p-4">
          <div className="text-xs text-slate-500">Late Arrivals</div>
          <div className="text-2xl font-semibold text-amber-700 mt-1">{summary.late_today}</div>
        </div>
        <div className="bg-white border border-slate-200 rounded-lg p-4">
          <div className="text-xs text-slate-500">Absent Today</div>
          <div className="text-2xl font-semibold text-rose-700 mt-1">{summary.absent_today}</div>
        </div>
      </div>

      {/* Live Attendance Logs Table */}
      <div className="bg-white border border-slate-200 rounded-lg overflow-hidden">
        <div className="px-5 py-4 border-b border-slate-200 flex items-center justify-between">
          <h2 className="text-sm font-semibold text-slate-900">Attendance Logs</h2>
          <select
            value={statusFilter}
            onChange={(e) => setStatusFilter(e.target.value)}
            className="text-xs border border-slate-200 rounded-md px-2.5 py-1.5 bg-white text-slate-700"
          >
            <option value="All">All Statuses</option>
            <option value="Present">Present</option>
            <option value="Late">Late</option>
            <option value="Absent">Absent</option>
          </select>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-sm text-left">
            <thead className="bg-slate-50 text-xs text-slate-500 border-b border-slate-200">
              <tr>
                <th className="px-4 py-2.5 font-medium">Employee</th>
                <th className="px-4 py-2.5 font-medium">Role</th>
                <th className="px-4 py-2.5 font-medium">Date</th>
                <th className="px-4 py-2.5 font-medium">Shift</th>
                <th className="px-4 py-2.5 font-medium">Clock In</th>
                <th className="px-4 py-2.5 font-medium">Clock Out</th>
                <th className="px-4 py-2.5 font-medium">Status</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {logs.map((row) => (
                <tr key={row.attendance_id} className="hover:bg-slate-50">
                  <td className="px-4 py-2.5 font-medium text-slate-900">{row.full_name}</td>
                  <td className="px-4 py-2.5 text-slate-600">{row.role_name}</td>
                  <td className="px-4 py-2.5 text-slate-600">{row.work_date.slice(0, 10)}</td>
                  <td className="px-4 py-2.5 text-slate-600">{row.shift_type}</td>
                  <td className="px-4 py-2.5 text-slate-600">
                    {row.clock_in ? new Date(row.clock_in).toLocaleTimeString() : '—'}
                  </td>
                  <td className="px-4 py-2.5 text-slate-600">
                    {row.clock_out ? new Date(row.clock_out).toLocaleTimeString() : '—'}
                  </td>
                  <td className="px-4 py-2.5">
                    <span className={`px-2 py-0.5 rounded-full text-xs border ${statusBadge(row.status)}`}>
                      {row.status}
                    </span>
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
