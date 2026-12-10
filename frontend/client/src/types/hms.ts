export type StaffRole =
  | 'Front Desk'
  | 'Manager'
  | 'Finance Officer'
  | 'Auditor'
  | 'HR Officer'
  | 'IT Admin';

export interface EmployeePublic {
  employee_id: number;
  full_name: string;
  role_name: StaffRole;
  department_name: string;
  phone?: string;
  hire_date?: string;
  username: string;
  is_active: boolean;
}

export interface AttendanceSummary {
  total_employees: number;
  present_today: number;
  late_today: number;
  absent_today: number;
}

export interface AttendanceLog {
  attendance_id: number;
  employee_id: number;
  full_name: string;
  role_name: string;
  department_name: string;
  work_date: string;
  shift_type: 'Morning' | 'Evening' | 'Night';
  clock_in: string | null;
  clock_out: string | null;
  status: 'Present' | 'Late' | 'Absent';
}

export interface GuestPublic {
  guest_id: number;
  full_name: string;
  id_type: 'CNIC' | 'Passport';
  masked_id_number: string;
  phone: string;
  email: string | null;
  loyalty_status: 'None' | 'Silver' | 'Gold' | 'Platinum';
  is_active: boolean;
}

export interface Room {
  room_number: string;
  floor_no: number;
  status: 'Available' | 'Occupied' | 'Cleaning' | 'Maintenance';
  room_type_id?: number;
  type_name: string;
  capacity: number;
  base_rate: number;
  bed_type: string;
}

export interface RoomOccupancyReport {
  room_type_id: number;
  type_name: string;
  capacity: number;
  base_rate: number;
  total_rooms: number;
  available_rooms: number;
  occupied_rooms: number;
  cleaning_rooms: number;
  maintenance_rooms: number;
}

export interface BookingChannel {
  channel_id: number;
  channel_name: 'Walk-in' | 'Phone' | 'Website' | 'Channel Manager';
  is_online: boolean;
  is_open: boolean;
}

export interface ChannelRevenueReport extends BookingChannel {
  total_reservations: number;
  completed_stays: number;
  cancelled_bookings: number;
  total_billed: number;
  total_collected: number;
}

export interface Reservation {
  reservation_id: number;
  guest_id: number;
  guest_name: string;
  channel_id: number;
  channel_name: string;
  is_online: boolean;
  employee_id: number | null;
  employee_name: string | null;
  check_in_date: string;
  check_out_date: string;
  guest_count: number;
  arriving_from: string | null;
  destination: string | null;
  status: 'Confirmed' | 'Checked-In' | 'Checked-Out' | 'Cancelled' | 'No-Show';
  rooms: string;
}

export interface InvoiceSummary {
  invoice_id: number;
  reservation_id: number;
  guest_name: string;
  issue_date: string;
  nights: number;
  subtotal: number;
  discount_source: 'Marketing' | 'Government' | 'Bank' | 'Loyalty' | null;
  discount_percent: number;
  discount_amount: number;
  taxable_amount: number;
  tax_percent: number;
  tax_amount: number;
  total_amount: number;
  amount_paid: number;
  balance_due: number;
  payment_status: 'Paid' | 'Partial' | 'Unpaid';
}

export interface Payment {
  payment_id: number;
  invoice_id: number;
  amount: number;
  payment_method: 'Cash' | 'Credit Card' | 'Bank Transfer';
  payment_date: string;
  reference_no: string | null;
}

export interface AuditLog {
  log_id: number;
  employee_id: number | null;
  employee_name: string | null;
  action_type: 'INSERT' | 'UPDATE' | 'DEACTIVATE';
  table_name: string;
  record_id: string;
  action_time: string;
  details: string | null;
}
