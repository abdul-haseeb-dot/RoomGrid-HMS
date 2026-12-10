import React, { useEffect, useState } from 'react';
import { Layout, NavTab } from './components/Layout';
import { api, getMockMode, setMockMode } from './services/api';
import { EmployeePublic } from './types/hms';
import { mockEmployees } from './data/mockData';
import { DashboardPage } from './pages/DashboardPage';
import { AttendancePage } from './pages/AttendancePage';
import { ReservationsPage } from './pages/ReservationsPage';
import { RoomsChannelsPage } from './pages/RoomsChannelsPage';
import { GuestsPage } from './pages/GuestsPage';
import { BillingPage } from './pages/BillingPage';
import { AuditStaffPage } from './pages/AuditStaffPage';

export function App() {
  const [activeTab, setActiveTab] = useState<NavTab>('dashboard');
  const [employees, setEmployees] = useState<EmployeePublic[]>(mockEmployees);
  const [currentUser, setCurrentUser] = useState<EmployeePublic>(mockEmployees[0]);
  const [mockMode, setMockModeState] = useState<boolean>(getMockMode());

  useEffect(() => {
    api.getEmployees().then((list) => {
      if (list.length) {
        setEmployees(list);
        setCurrentUser(list[0]);
      }
    });
  }, [mockMode]);

  const handleToggleMock = () => {
    const next = !mockMode;
    setMockMode(next);
    setMockModeState(next);
  };

  return (
    <Layout
      activeTab={activeTab}
      setActiveTab={setActiveTab}
      currentUser={currentUser}
      employees={employees}
      onSwitchUser={setCurrentUser}
      mockMode={mockMode}
      onToggleMock={handleToggleMock}
    >
      {activeTab === 'dashboard' && <DashboardPage />}
      {activeTab === 'attendance' && <AttendancePage currentUser={currentUser} />}
      {activeTab === 'reservations' && <ReservationsPage currentUser={currentUser} />}
      {activeTab === 'rooms' && <RoomsChannelsPage currentUser={currentUser} />}
      {activeTab === 'guests' && <GuestsPage />}
      {activeTab === 'billing' && <BillingPage />}
      {activeTab === 'audit' && <AuditStaffPage />}
    </Layout>
  );
}

export default App;
