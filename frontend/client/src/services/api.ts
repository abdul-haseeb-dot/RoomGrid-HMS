import {
  AttendanceLog,
  AttendanceSummary,
  AuditLog,
  BookingChannel,
  ChannelRevenueReport,
  EmployeePublic,
  GuestPublic,
  InvoiceSummary,
  Payment,
  Reservation,
  Room,
  RoomOccupancyReport,
} from '../types/hms';
import {
  mockAttendanceLogs,
  mockAuditLogs,
  mockChannelRevenue,
  mockChannels,
  mockEmployees,
  mockGuests,
  mockInvoices,
  mockOccupancy,
  mockPayments,
  mockReservations,
  mockRooms,
} from '../data/mockData';

const API_BASE = import.meta.env.VITE_API_URL || 'http://localhost:5000/api';

let useMockMode = false;

export const setMockMode = (enabled: boolean) => {
  useMockMode = enabled;
};

export const getMockMode = () => useMockMode;

// Mutable in-memory store for Mock Fallback Mode
const mockState = {
  employees: [...mockEmployees],
  attendance: [...mockAttendanceLogs],
  guests: [...mockGuests],
  rooms: [...mockRooms],
  occupancy: [...mockOccupancy],
  channels: [...mockChannels],
  channelRevenue: [...mockChannelRevenue],
  reservations: [...mockReservations],
  invoices: [...mockInvoices],
  payments: [...mockPayments],
  auditLogs: [...mockAuditLogs],
};

function inferShiftAndStatus(now = new Date()): { shift_type: 'Morning' | 'Evening' | 'Night'; status: 'Present' | 'Late' } {
  const mins = now.getHours() * 60 + now.getMinutes();
  let shift_type: 'Morning' | 'Evening' | 'Night' = 'Morning';
  let startMins = 7 * 60;
  if (mins >= 14 * 60 && mins < 22 * 60) {
    shift_type = 'Evening';
    startMins = 15 * 60;
  } else if (mins >= 22 * 60 || mins < 6 * 60) {
    shift_type = 'Night';
    startMins = mins >= 22 * 60 ? 23 * 60 : -60;
  }
  return { shift_type, status: mins <= startMins + 15 ? 'Present' : 'Late' };
}

async function request<T>(path: string, options?: RequestInit): Promise<T> {
  if (useMockMode) {
    throw new Error('MOCK_MODE');
  }
  const res = await fetch(`${API_BASE}${path}`, {
    headers: { 'Content-Type': 'application/json', ...(options?.headers || {}) },
    ...options,
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) {
    throw new Error(data.error || `Request failed (${res.status})`);
  }
  return data as T;
}

export const api = {
  async getEmployees(): Promise<EmployeePublic[]> {
    try {
      return await request<EmployeePublic[]>('/auth/employees');
    } catch {
      return mockState.employees.filter((e) => e.is_active);
    }
  },

  async login(username: string, password?: string): Promise<EmployeePublic> {
    try {
      return await request<EmployeePublic>('/auth/login', {
        method: 'POST',
        body: JSON.stringify({ username, password }),
      });
    } catch (err) {
      if (!useMockMode && (err as Error).message !== 'MOCK_MODE' && !String(err).includes('Failed to fetch')) {
        throw err;
      }
      const emp = mockState.employees.find((e) => e.username === username && e.is_active);
      if (!emp) throw new Error('User not found or deactivated');
      return emp;
    }
  },

  async getAttendance(params?: { date?: string; employee_id?: number; status?: string }): Promise<{
    summary: AttendanceSummary;
    logs: AttendanceLog[];
  }> {
    try {
      const qs = new URLSearchParams();
      if (params?.date) qs.set('date', params.date);
      if (params?.employee_id) qs.set('employee_id', String(params.employee_id));
      if (params?.status) qs.set('status', params.status);
      return await request(`/attendance?${qs.toString()}`);
    } catch {
      const today = new Date().toISOString().slice(0, 10);
      const todayLogs = mockState.attendance.filter((a) => a.work_date === (params?.date || today));
      let logs = [...mockState.attendance];
      if (params?.date) logs = logs.filter((l) => l.work_date === params.date);
      if (params?.employee_id) logs = logs.filter((l) => l.employee_id === params.employee_id);
      if (params?.status) logs = logs.filter((l) => l.status === params.status);
      return {
        summary: {
          total_employees: mockState.employees.filter((e) => e.is_active).length,
          present_today: todayLogs.filter((l) => l.status === 'Present').length,
          late_today: todayLogs.filter((l) => l.status === 'Late').length,
          absent_today: todayLogs.filter((l) => l.status === 'Absent').length,
        },
        logs,
      };
    }
  },

  async clockIn(employee_id: number): Promise<AttendanceLog> {
    try {
      return await request('/attendance/clock-in', {
        method: 'POST',
        body: JSON.stringify({ employee_id }),
      });
    } catch (err) {
      if (!useMockMode && (err as Error).message !== 'MOCK_MODE' && !String(err).includes('Failed to fetch')) {
        throw err;
      }
      const now = new Date();
      const today = now.toISOString().slice(0, 10);
      if (mockState.attendance.some((a) => a.employee_id === employee_id && a.work_date === today)) {
        throw new Error('BR17 Violation: Already clocked in today.');
      }
      const emp = mockState.employees.find((e) => e.employee_id === employee_id)!;
      const { shift_type, status } = inferShiftAndStatus(now);
      const row: AttendanceLog = {
        attendance_id: mockState.attendance.length + 1,
        employee_id,
        full_name: emp.full_name,
        role_name: emp.role_name,
        department_name: emp.department_name,
        work_date: today,
        shift_type,
        clock_in: now.toISOString(),
        clock_out: null,
        status,
      };
      mockState.attendance.unshift(row);
      return row;
    }
  },

  async clockOut(employee_id: number): Promise<AttendanceLog> {
    try {
      return await request('/attendance/clock-out', {
        method: 'POST',
        body: JSON.stringify({ employee_id }),
      });
    } catch (err) {
      if (!useMockMode && (err as Error).message !== 'MOCK_MODE' && !String(err).includes('Failed to fetch')) {
        throw err;
      }
      const today = new Date().toISOString().slice(0, 10);
      const row = mockState.attendance.find(
        (a) => a.employee_id === employee_id && a.work_date === today && a.clock_in && !a.clock_out
      );
      if (!row) throw new Error('No active clock-in found for today.');
      row.clock_out = new Date().toISOString();
      return { ...row };
    }
  },

  async getRoomsOverview(): Promise<{
    rooms: Room[];
    occupancy: RoomOccupancyReport[];
    channels: BookingChannel[];
    channel_revenue: ChannelRevenueReport[];
  }> {
    try {
      return await request('/rooms');
    } catch {
      return {
        rooms: mockState.rooms,
        occupancy: mockState.occupancy,
        channels: mockState.channels,
        channel_revenue: mockState.channelRevenue,
      };
    }
  },

  async getAvailableRooms(check_in: string, check_out: string): Promise<Room[]> {
    try {
      return await request(`/rooms/available?check_in=${check_in}&check_out=${check_out}`);
    } catch {
      return mockState.rooms.filter((r) => r.status !== 'Maintenance');
    }
  },

  async updateRoomStatus(roomNumber: string, status: Room['status'], employee_id: number) {
    try {
      return await request(`/rooms/${roomNumber}/status`, {
        method: 'PATCH',
        body: JSON.stringify({ status, employee_id }),
      });
    } catch (err) {
      if (!useMockMode && (err as Error).message !== 'MOCK_MODE' && !String(err).includes('Failed to fetch')) {
        throw err;
      }
      const r = mockState.rooms.find((x) => x.room_number === roomNumber);
      if (r) {
        if (r.status === 'Occupied') throw new Error('BR4 Violation: Check guest out first.');
        r.status = status;
      }
      return { message: 'Room status updated' };
    }
  },

  async toggleChannel(channelId: number, is_open: boolean, employee_id: number) {
    try {
      return await request(`/rooms/channels/${channelId}`, {
        method: 'PATCH',
        body: JSON.stringify({ is_open, employee_id }),
      });
    } catch (err) {
      if (!useMockMode && (err as Error).message !== 'MOCK_MODE' && !String(err).includes('Failed to fetch')) {
        throw err;
      }
      const ch = mockState.channels.find((c) => c.channel_id === channelId);
      if (ch && ch.is_online) ch.is_open = is_open;
      return { message: 'Channel updated' };
    }
  },

  async getGuests(): Promise<GuestPublic[]> {
    try {
      return await request('/guests');
    } catch {
      return mockState.guests;
    }
  },

  async createGuest(payload: {
    full_name: string;
    id_type: 'CNIC' | 'Passport';
    id_number: string;
    phone: string;
    email?: string;
    home_address?: string;
  }) {
    try {
      return await request('/guests', { method: 'POST', body: JSON.stringify(payload) });
    } catch (err) {
      if (!useMockMode && (err as Error).message !== 'MOCK_MODE' && !String(err).includes('Failed to fetch')) {
        throw err;
      }
      const g: GuestPublic = {
        guest_id: mockState.guests.length + 1,
        full_name: payload.full_name,
        id_type: payload.id_type,
        masked_id_number: `*****${payload.id_number.slice(-4)}`,
        phone: payload.phone,
        email: payload.email || null,
        loyalty_status: 'None',
        is_active: true,
      };
      mockState.guests.unshift(g);
      return g;
    }
  },

  async deactivateGuest(guestId: number) {
    try {
      return await request(`/guests/${guestId}/deactivate`, { method: 'PATCH' });
    } catch {
      const g = mockState.guests.find((x) => x.guest_id === guestId);
      if (g) g.is_active = false;
      return g;
    }
  },

  async getReservations(status?: string): Promise<Reservation[]> {
    try {
      const qs = status && status !== 'All' ? `?status=${encodeURIComponent(status)}` : '';
      return await request(`/reservations${qs}`);
    } catch {
      return status && status !== 'All'
        ? mockState.reservations.filter((r) => r.status === status)
        : mockState.reservations;
    }
  },

  async createReservation(payload: {
    guest_id: number;
    channel_id: number;
    employee_id: number;
    check_in_date: string;
    check_out_date: string;
    guest_count: number;
    room_numbers: string[];
  }): Promise<{ reservation_id: number }> {
    try {
      return await request<{ reservation_id: number }>('/reservations', {
        method: 'POST',
        body: JSON.stringify(payload),
      });
    } catch (err) {
      if (!useMockMode && (err as Error).message !== 'MOCK_MODE' && !String(err).includes('Failed to fetch')) {
        throw err;
      }
      const guest = mockState.guests.find((g) => g.guest_id === payload.guest_id);
      const ch = mockState.channels.find((c) => c.channel_id === payload.channel_id);
      const emp = mockState.employees.find((e) => e.employee_id === payload.employee_id);
      if (ch?.is_online && !ch.is_open) {
        throw new Error('BR8 Violation: Online channel is closed.');
      }
      const newId = 100 + mockState.reservations.length + 1;
      mockState.reservations.unshift({
        reservation_id: newId,
        guest_id: payload.guest_id,
        guest_name: guest?.full_name || 'Guest',
        channel_id: payload.channel_id,
        channel_name: ch?.channel_name || 'Walk-in',
        is_online: Boolean(ch?.is_online),
        employee_id: ch?.is_online ? null : payload.employee_id,
        employee_name: ch?.is_online ? null : emp?.full_name || null,
        check_in_date: payload.check_in_date,
        check_out_date: payload.check_out_date,
        guest_count: payload.guest_count,
        arriving_from: null,
        destination: null,
        status: 'Confirmed',
        rooms: payload.room_numbers.join(', '),
      });
      return { reservation_id: newId };
    }
  },

  async checkIn(id: number, employee_id: number, arriving_from: string, destination: string) {
    try {
      return await request(`/reservations/${id}/check-in`, {
        method: 'POST',
        body: JSON.stringify({ employee_id, arriving_from, destination }),
      });
    } catch (err) {
      if (!useMockMode && (err as Error).message !== 'MOCK_MODE' && !String(err).includes('Failed to fetch')) {
        throw err;
      }
      const r = mockState.reservations.find((x) => x.reservation_id === id);
      if (r) {
        r.status = 'Checked-In';
        r.arriving_from = arriving_from;
        r.destination = destination;
      }
      return { message: 'Checked in' };
    }
  },

  async checkOut(
    id: number,
    employee_id: number,
    tax_percent: number,
    discount_source?: string,
    discount_percent?: number
  ): Promise<{ invoice_id: number; message?: string }> {
    try {
      return await request<{ invoice_id: number; message?: string }>(`/reservations/${id}/check-out`, {
        method: 'POST',
        body: JSON.stringify({ employee_id, tax_percent, discount_source, discount_percent }),
      });
    } catch (err) {
      if (!useMockMode && (err as Error).message !== 'MOCK_MODE' && !String(err).includes('Failed to fetch')) {
        throw err;
      }
      const r = mockState.reservations.find((x) => x.reservation_id === id);
      if (r) r.status = 'Checked-Out';
      const invId = 500 + mockState.invoices.length + 1;
      const subtotal = 56000;
      const discPct = discount_percent || 0;
      const discAmt = Math.round((subtotal * discPct) / 100);
      const taxable = subtotal - discAmt;
      const taxAmt = Math.round((taxable * tax_percent) / 100);
      mockState.invoices.unshift({
        invoice_id: invId,
        reservation_id: id,
        guest_name: r?.guest_name || 'Guest',
        issue_date: new Date().toISOString().slice(0, 10),
        nights: 2,
        subtotal,
        discount_source: (discount_source as InvoiceSummary['discount_source']) || null,
        discount_percent: discPct,
        discount_amount: discAmt,
        taxable_amount: taxable,
        tax_percent,
        tax_amount: taxAmt,
        total_amount: taxable + taxAmt,
        amount_paid: 0,
        balance_due: taxable + taxAmt,
        payment_status: 'Unpaid',
      });
      return { invoice_id: invId };
    }
  },

  async cancelReservation(id: number, employee_id: number) {
    try {
      return await request(`/reservations/${id}/cancel`, {
        method: 'POST',
        body: JSON.stringify({ employee_id }),
      });
    } catch {
      const r = mockState.reservations.find((x) => x.reservation_id === id);
      if (r) r.status = 'Cancelled';
      return { message: 'Cancelled' };
    }
  },

  async getBilling(): Promise<{ invoices: InvoiceSummary[]; payments: Payment[] }> {
    try {
      return await request('/billing');
    } catch {
      return { invoices: mockState.invoices, payments: mockState.payments };
    }
  },

  async recordPayment(payload: {
    invoice_id: number;
    amount: number;
    payment_method: 'Cash' | 'Credit Card' | 'Bank Transfer';
    reference_no?: string;
  }) {
    try {
      return await request('/billing/payments', {
        method: 'POST',
        body: JSON.stringify(payload),
      });
    } catch (err) {
      if (!useMockMode && (err as Error).message !== 'MOCK_MODE' && !String(err).includes('Failed to fetch')) {
        throw err;
      }
      const inv = mockState.invoices.find((i) => i.invoice_id === payload.invoice_id);
      if (inv) {
        if (inv.discount_source === 'Bank' && payload.payment_method !== 'Credit Card') {
          throw new Error('BR13 Violation: Bank discount requires Credit Card.');
        }
        if (payload.amount > inv.balance_due) {
          throw new Error('BR14 Violation: Payment exceeds balance due.');
        }
        inv.amount_paid += payload.amount;
        inv.balance_due -= payload.amount;
        inv.payment_status = inv.balance_due === 0 ? 'Paid' : 'Partial';
      }
      mockState.payments.unshift({
        payment_id: 900 + mockState.payments.length + 1,
        invoice_id: payload.invoice_id,
        amount: payload.amount,
        payment_method: payload.payment_method,
        payment_date: new Date().toISOString(),
        reference_no: payload.reference_no || null,
      });
      return { message: 'Payment recorded' };
    }
  },

  async getAuditLogs(): Promise<AuditLog[]> {
    try {
      return await request('/admin/audit-logs');
    } catch {
      return mockState.auditLogs;
    }
  },

  async getStaff(): Promise<EmployeePublic[]> {
    try {
      return await request('/admin/staff');
    } catch {
      return mockState.employees;
    }
  },

  async deactivateStaff(id: number) {
    try {
      return await request(`/admin/staff/${id}/deactivate`, { method: 'PATCH' });
    } catch {
      const e = mockState.employees.find((x) => x.employee_id === id);
      if (e) e.is_active = false;
      return e;
    }
  },
};
