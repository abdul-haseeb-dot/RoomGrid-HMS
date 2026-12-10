import {
  AttendanceLog,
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

const today = new Date().toISOString().slice(0, 10);

export const mockEmployees: EmployeePublic[] = [
  { employee_id: 1, full_name: 'Ahmed Raza', role_name: 'Front Desk', department_name: 'Front Office', phone: '0310-1234567', username: 'ahmed.raza', is_active: true },
  { employee_id: 2, full_name: 'Sana Malik', role_name: 'Front Desk', department_name: 'Front Office', phone: '0317-2345678', username: 'sana.malik', is_active: true },
  { employee_id: 11, full_name: 'Imran Sheikh', role_name: 'Manager', department_name: 'Management', phone: '0321-3456789', username: 'imran.sheikh', is_active: true },
  { employee_id: 14, full_name: 'Rabia Khan', role_name: 'Finance Officer', department_name: 'Finance', phone: '0333-4567890', username: 'rabia.khan', is_active: true },
  { employee_id: 18, full_name: 'Farhan Zaidi', role_name: 'Auditor', department_name: 'Audit', phone: '0300-5678901', username: 'farhan.zaidi', is_active: true },
  { employee_id: 20, full_name: 'Amna Shahid', role_name: 'HR Officer', department_name: 'Human Resources', phone: '0345-6789012', username: 'amna.shahid', is_active: true },
  { employee_id: 23, full_name: 'Adeel Haider', role_name: 'IT Admin', department_name: 'Information Technology', phone: '0312-7890123', username: 'adeel.haider', is_active: true },
];

export const mockAttendanceLogs: AttendanceLog[] = [
  { attendance_id: 1, employee_id: 11, full_name: 'Imran Sheikh', role_name: 'Manager', department_name: 'Management', work_date: today, shift_type: 'Morning', clock_in: `${today}T06:56:00`, clock_out: null, status: 'Present' },
  { attendance_id: 2, employee_id: 14, full_name: 'Rabia Khan', role_name: 'Finance Officer', department_name: 'Finance', work_date: today, shift_type: 'Morning', clock_in: `${today}T07:03:00`, clock_out: null, status: 'Present' },
  { attendance_id: 3, employee_id: 2, full_name: 'Sana Malik', role_name: 'Front Desk', department_name: 'Front Office', work_date: today, shift_type: 'Morning', clock_in: `${today}T07:24:00`, clock_out: null, status: 'Late' },
  { attendance_id: 4, employee_id: 18, full_name: 'Farhan Zaidi', role_name: 'Auditor', department_name: 'Audit', work_date: today, shift_type: 'Morning', clock_in: null, clock_out: null, status: 'Absent' },
];

export const mockGuests: GuestPublic[] = [
  { guest_id: 1, full_name: 'Tariq Mahmood', id_type: 'CNIC', masked_id_number: '***********01-3', phone: '0300-1122334', email: 'tariq@gmail.com', loyalty_status: 'Gold', is_active: true },
  { guest_id: 2, full_name: 'Asif Mahmood', id_type: 'Passport', masked_id_number: '*****4518', phone: '+44 7700 900141', email: 'asif.mahmood@outlook.com', loyalty_status: 'Platinum', is_active: true },
  { guest_id: 3, full_name: 'Ayesha Siddiqui', id_type: 'CNIC', masked_id_number: '***********44-2', phone: '0321-9988776', email: 'ayesha.s@gmail.com', loyalty_status: 'Silver', is_active: true },
];

export const mockRooms: Room[] = [
  { room_number: '101', floor_no: 1, status: 'Available', type_name: 'Deluxe Room', capacity: 2, base_rate: 28000, bed_type: 'Queen' },
  { room_number: '102', floor_no: 1, status: 'Occupied', type_name: 'Deluxe Room', capacity: 2, base_rate: 28000, bed_type: 'Queen' },
  { room_number: '201', floor_no: 2, status: 'Cleaning', type_name: 'Twin Room', capacity: 2, base_rate: 30000, bed_type: '2 Twin Beds' },
  { room_number: '305', floor_no: 3, status: 'Maintenance', type_name: 'Deluxe Room', capacity: 2, base_rate: 28000, bed_type: 'Queen' },
  { room_number: '408', floor_no: 4, status: 'Available', type_name: 'Executive Room', capacity: 2, base_rate: 38000, bed_type: 'King' },
  { room_number: '509', floor_no: 5, status: 'Available', type_name: 'Family Room', capacity: 4, base_rate: 48000, bed_type: '2 Queen Beds' },
];

export const mockOccupancy: RoomOccupancyReport[] = [
  { room_type_id: 1, type_name: 'Deluxe Room', capacity: 2, base_rate: 28000, total_rooms: 24, available_rooms: 14, occupied_rooms: 7, cleaning_rooms: 2, maintenance_rooms: 1 },
  { room_type_id: 2, type_name: 'Twin Room', capacity: 2, base_rate: 30000, total_rooms: 10, available_rooms: 6, occupied_rooms: 3, cleaning_rooms: 1, maintenance_rooms: 0 },
  { room_type_id: 3, type_name: 'Executive Room', capacity: 2, base_rate: 38000, total_rooms: 16, available_rooms: 9, occupied_rooms: 6, cleaning_rooms: 1, maintenance_rooms: 0 },
  { room_type_id: 4, type_name: 'Family Room', capacity: 4, base_rate: 48000, total_rooms: 8, available_rooms: 5, occupied_rooms: 2, cleaning_rooms: 0, maintenance_rooms: 1 },
];

export const mockChannels: BookingChannel[] = [
  { channel_id: 1, channel_name: 'Walk-in', is_online: false, is_open: true },
  { channel_id: 2, channel_name: 'Phone', is_online: false, is_open: true },
  { channel_id: 3, channel_name: 'Website', is_online: true, is_open: true },
  { channel_id: 4, channel_name: 'Channel Manager', is_online: true, is_open: true },
];

export const mockChannelRevenue: ChannelRevenueReport[] = [
  { channel_id: 1, channel_name: 'Walk-in', is_online: false, is_open: true, total_reservations: 42, completed_stays: 38, cancelled_bookings: 0, total_billed: 3120000, total_collected: 2980000 },
  { channel_id: 2, channel_name: 'Phone', is_online: false, is_open: true, total_reservations: 39, completed_stays: 34, cancelled_bookings: 3, total_billed: 2840000, total_collected: 2750000 },
  { channel_id: 3, channel_name: 'Website', is_online: true, is_open: true, total_reservations: 85, completed_stays: 74, cancelled_bookings: 6, total_billed: 6410000, total_collected: 6150000 },
  { channel_id: 4, channel_name: 'Channel Manager', is_online: true, is_open: true, total_reservations: 71, completed_stays: 60, cancelled_bookings: 7, total_billed: 5290000, total_collected: 5120000 },
];

export const mockReservations: Reservation[] = [
  {
    reservation_id: 101,
    guest_id: 1,
    guest_name: 'Tariq Mahmood',
    channel_id: 1,
    channel_name: 'Walk-in',
    is_online: false,
    employee_id: 1,
    employee_name: 'Ahmed Raza',
    check_in_date: today,
    check_out_date: '2026-12-13',
    guest_count: 2,
    arriving_from: 'Lahore',
    destination: 'Karachi',
    status: 'Checked-In',
    rooms: '102',
  },
  {
    reservation_id: 102,
    guest_id: 2,
    guest_name: 'Asif Mahmood',
    channel_id: 3,
    channel_name: 'Website',
    is_online: true,
    employee_id: null,
    employee_name: null,
    check_in_date: today,
    check_out_date: '2026-12-14',
    guest_count: 2,
    arriving_from: null,
    destination: null,
    status: 'Confirmed',
    rooms: '408',
  },
];

export const mockInvoices: InvoiceSummary[] = [
  {
    invoice_id: 501,
    reservation_id: 98,
    guest_name: 'Ayesha Siddiqui',
    issue_date: today,
    nights: 3,
    subtotal: 84000,
    discount_source: 'Bank',
    discount_percent: 15,
    discount_amount: 12600,
    taxable_amount: 71400,
    tax_percent: 15,
    tax_amount: 10710,
    total_amount: 82110,
    amount_paid: 40000,
    balance_due: 42110,
    payment_status: 'Partial',
  },
];

export const mockPayments: Payment[] = [
  {
    payment_id: 901,
    invoice_id: 501,
    amount: 40000,
    payment_method: 'Credit Card',
    payment_date: `${today}T11:20:00`,
    reference_no: 'CC-261210-482910',
  },
];

export const mockAuditLogs: AuditLog[] = [
  { log_id: 1, employee_id: 1, employee_name: 'Ahmed Raza', action_type: 'UPDATE', table_name: 'reservation', record_id: '101', action_time: `${today}T10:15:00`, details: 'Reservation status=Checked-In' },
  { log_id: 2, employee_id: null, employee_name: null, action_type: 'INSERT', table_name: 'invoice', record_id: '501', action_time: `${today}T11:10:00`, details: 'Invoice for reservation 98, tax=15%' },
  { log_id: 3, employee_id: null, employee_name: null, action_type: 'INSERT', table_name: 'payment', record_id: '901', action_time: `${today}T11:20:00`, details: 'Payment 40000 via Credit Card for invoice 501' },
];
