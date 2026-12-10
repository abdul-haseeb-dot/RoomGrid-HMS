import React from 'react';
import {
  LayoutDashboard,
  Clock,
  CalendarCheck,
  BedDouble,
  Users,
  Receipt,
  ShieldCheck,
  Database,
} from 'lucide-react';
import { EmployeePublic } from '../types/hms';

export type NavTab =
  | 'dashboard'
  | 'attendance'
  | 'reservations'
  | 'rooms'
  | 'guests'
  | 'billing'
  | 'audit';

interface LayoutProps {
  activeTab: NavTab;
  setActiveTab: (tab: NavTab) => void;
  currentUser: EmployeePublic;
  employees: EmployeePublic[];
  onSwitchUser: (emp: EmployeePublic) => void;
  mockMode: boolean;
  onToggleMock: () => void;
  children: React.ReactNode;
}

const NAV_ITEMS: { id: NavTab; label: string; icon: React.ReactNode }[] = [
  { id: 'dashboard', label: 'Overview', icon: <LayoutDashboard className="w-4 h-4" /> },
  { id: 'attendance', label: 'Attendance & Portal', icon: <Clock className="w-4 h-4" /> },
  { id: 'reservations', label: 'Reservations', icon: <CalendarCheck className="w-4 h-4" /> },
  { id: 'rooms', label: 'Rooms & Channels', icon: <BedDouble className="w-4 h-4" /> },
  { id: 'guests', label: 'Guests', icon: <Users className="w-4 h-4" /> },
  { id: 'billing', label: 'Invoices & Payments', icon: <Receipt className="w-4 h-4" /> },
  { id: 'audit', label: 'Audit & Staff', icon: <ShieldCheck className="w-4 h-4" /> },
];

export const Layout: React.FC<LayoutProps> = ({
  activeTab,
  setActiveTab,
  currentUser,
  employees,
  onSwitchUser,
  mockMode,
  onToggleMock,
  children,
}) => {
  return (
    <div className="min-h-screen flex bg-slate-50 text-slate-900">
      <aside className="w-60 bg-white border-r border-slate-200 flex flex-col justify-between">
        <div>
          <div className="px-5 py-5 border-b border-slate-200">
            <div className="text-sm font-semibold tracking-tight text-slate-900">RoomGrid HMS</div>
            <div className="text-xs text-slate-500 mt-0.5">Hotel Operations & OLTP</div>
          </div>

          <nav className="p-3 space-y-1">
            {NAV_ITEMS.map((item) => {
              const active = activeTab === item.id;
              return (
                <button
                  key={item.id}
                  onClick={() => setActiveTab(item.id)}
                  className={`w-full flex items-center gap-2.5 px-3 py-2 rounded-md text-sm transition-colors ${
                    active
                      ? 'bg-slate-900 text-white font-medium'
                      : 'text-slate-600 hover:bg-slate-100 hover:text-slate-900'
                  }`}
                >
                  {item.icon}
                  <span>{item.label}</span>
                </button>
              );
            })}
          </nav>
        </div>

        <div className="p-4 border-t border-slate-200 space-y-3">
          <div>
            <label className="block text-[11px] font-medium uppercase tracking-wider text-slate-400 mb-1">
              Active Staff Account
            </label>
            <select
              value={currentUser.employee_id}
              onChange={(e) => {
                const found = employees.find((x) => x.employee_id === Number(e.target.value));
                if (found) onSwitchUser(found);
              }}
              className="w-full text-xs bg-white border border-slate-200 rounded-md px-2.5 py-1.5 text-slate-800 focus:outline-none focus:border-slate-400"
            >
              {employees.map((emp) => (
                <option key={emp.employee_id} value={emp.employee_id}>
                  {emp.full_name} ({emp.role_name})
                </option>
              ))}
            </select>
          </div>

          <button
            onClick={onToggleMock}
            className="w-full flex items-center justify-between px-2.5 py-1.5 rounded-md border border-slate-200 text-xs text-slate-600 hover:bg-slate-50"
          >
            <span className="flex items-center gap-1.5">
              <Database className="w-3.5 h-3.5" />
              {mockMode ? 'Mock Mode' : 'Live API'}
            </span>
            <span
              className={`px-1.5 py-0.5 rounded text-[10px] font-medium ${
                mockMode ? 'bg-amber-100 text-amber-800' : 'bg-emerald-100 text-emerald-800'
              }`}
            >
              {mockMode ? 'ON' : 'LOCAL'}
            </span>
          </button>
        </div>
      </aside>

      <main className="flex-1 flex flex-col min-w-0">
        <header className="bg-white border-b border-slate-200 px-8 py-4 flex items-center justify-between">
          <div>
            <h1 className="text-lg font-semibold text-slate-900">
              {NAV_ITEMS.find((n) => n.id === activeTab)?.label}
            </h1>
            <p className="text-xs text-slate-500">
              Signed in as <span className="font-medium text-slate-700">{currentUser.full_name}</span> ·{' '}
              {currentUser.role_name} ({currentUser.department_name})
            </p>
          </div>
          <div className="text-xs text-slate-500">
            API: <code className="bg-slate-100 px-1.5 py-0.5 rounded text-slate-700">{mockMode ? 'Mock Fallback' : 'localhost:5000/api'}</code>
          </div>
        </header>

        <div className="p-8 max-w-7xl w-full mx-auto space-y-6">{children}</div>
      </main>
    </div>
  );
};
