import React, { useEffect, useState } from 'react';
import { api } from '../services/api';
import { BookingChannel, EmployeePublic, GuestPublic, Reservation, Room } from '../types/hms';

interface Props {
  currentUser: EmployeePublic;
}

export const ReservationsPage: React.FC<Props> = ({ currentUser }) => {
  const [reservations, setReservations] = useState<Reservation[]>([]);
  const [guests, setGuests] = useState<GuestPublic[]>([]);
  const [channels, setChannels] = useState<BookingChannel[]>([]);
  const [availableRooms, setAvailableRooms] = useState<Room[]>([]);
  const [statusFilter, setStatusFilter] = useState('All');

  const today = new Date().toISOString().slice(0, 10);
  const tomorrow = new Date(Date.now() + 86400000).toISOString().slice(0, 10);

  const [guestId, setGuestId] = useState<number>(1);
  const [channelId, setChannelId] = useState<number>(1);
  const [checkInDate, setCheckInDate] = useState(today);
  const [checkOutDate, setCheckOutDate] = useState(tomorrow);
  const [guestCount, setGuestCount] = useState(2);
  const [selectedRooms, setSelectedRooms] = useState<string[]>([]);
  const [feedback, setFeedback] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);

  const loadAll = async () => {
    const [resList, guestList, roomData] = await Promise.all([
      api.getReservations(statusFilter),
      api.getGuests(),
      api.getRoomsOverview(),
    ]);
    setReservations(resList);
    const activeGuests = guestList.filter((g) => g.is_active);
    setGuests(activeGuests);
    setChannels(roomData.channels);
    if (activeGuests.length && !activeGuests.some((g) => g.guest_id === guestId)) setGuestId(activeGuests[0].guest_id);
  };

  const loadAvailableRooms = async () => {
    if (!checkInDate || !checkOutDate || checkOutDate <= checkInDate) {
      setAvailableRooms([]);
      setSelectedRooms([]);
      return;
    }
    const rooms = await api.getAvailableRooms(checkInDate, checkOutDate);
    setAvailableRooms(rooms);
    setSelectedRooms((prev) => prev.filter((num) => rooms.some((r) => r.room_number === num)));
  };

  useEffect(() => {
    loadAll();
  }, [statusFilter]);

  useEffect(() => {
    loadAvailableRooms();
  }, [checkInDate, checkOutDate]);

  const toggleRoom = (roomNum: string) => {
    setSelectedRooms((prev) =>
      prev.includes(roomNum) ? prev.filter((r) => r !== roomNum) : [...prev, roomNum]
    );
  };

  const handleCreate = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    setFeedback(null);
    try {
      const res = await api.createReservation({
        guest_id: guestId,
        channel_id: channelId,
        employee_id: currentUser.employee_id,
        check_in_date: checkInDate,
        check_out_date: checkOutDate,
        guest_count: guestCount,
        room_numbers: selectedRooms,
      });
      setFeedback(`Reservation #${res.reservation_id} created via sp_create_reservation.`);
      setSelectedRooms([]);
      await Promise.all([loadAll(), loadAvailableRooms()]);
    } catch (err) {
      setError((err as Error).message);
    }
  };

  const handleCheckIn = async (id: number) => {
    const arrivingFrom = window.prompt('Arriving from (city/address):', 'Lahore');
    const destination = window.prompt('Destination (city/address):', 'Karachi');
    if (!arrivingFrom || !destination) return;
    setError(null);
    try {
      await api.checkIn(id, currentUser.employee_id, arrivingFrom, destination);
      setFeedback(`Reservation #${id} checked in.`);
      await Promise.all([loadAll(), loadAvailableRooms()]);
    } catch (err) {
      setError((err as Error).message);
    }
  };

  const handleCheckOut = async (id: number) => {
    const taxStr = window.prompt('Tax % (default 15):', '15');
    if (taxStr === null) return;
    const discSource = window.prompt('Discount source (Marketing, Government, Bank, Loyalty, or blank):', '');
    if (discSource === null) return;
    const trimmedSource = discSource.trim();
    let discPct = 0;
    if (trimmedSource) {
      const discPctStr = window.prompt('Discount %:', '10');
      if (discPctStr === null) return;
      discPct = Number(discPctStr || 0);
    }
    setError(null);
    try {
      const res = await api.checkOut(
        id,
        currentUser.employee_id,
        Number(taxStr || 15),
        trimmedSource || undefined,
        discPct
      );
      setFeedback(`Checked out reservation #${id}. Invoice #${res.invoice_id} generated.`);
      await Promise.all([loadAll(), loadAvailableRooms()]);
    } catch (err) {
      setError((err as Error).message);
    }
  };

  const handleCancel = async (id: number) => {
    setError(null);
    try {
      await api.cancelReservation(id, currentUser.employee_id);
      setFeedback(`Reservation #${id} cancelled.`);
      await Promise.all([loadAll(), loadAvailableRooms()]);
    } catch (err) {
      setError((err as Error).message);
    }
  };

  return (
    <div className="space-y-6">
      <form onSubmit={handleCreate} className="bg-white border border-slate-200 rounded-lg p-5 space-y-4">
        <div className="flex items-center justify-between">
          <h2 className="text-sm font-semibold text-slate-900">New Reservation (sp_create_reservation)</h2>
          <span className="text-xs text-slate-500">Auto-snapshots rate_applied & checks overlap/capacity</span>
        </div>

        <div className="grid grid-cols-1 md:grid-cols-5 gap-3">
          <div>
            <label className="block text-xs text-slate-500 mb-1">Guest</label>
            <select
              value={guestId}
              onChange={(e) => setGuestId(Number(e.target.value))}
              className="w-full text-sm border border-slate-200 rounded-md px-2.5 py-1.5 bg-white"
            >
              {guests.map((g) => (
                <option key={g.guest_id} value={g.guest_id}>
                  {g.full_name}
                </option>
              ))}
            </select>
          </div>
          <div>
            <label className="block text-xs text-slate-500 mb-1">Channel</label>
            <select
              value={channelId}
              onChange={(e) => setChannelId(Number(e.target.value))}
              className="w-full text-sm border border-slate-200 rounded-md px-2.5 py-1.5 bg-white"
            >
              {channels.map((c) => (
                <option key={c.channel_id} value={c.channel_id} disabled={!c.is_open}>
                  {c.channel_name} {!c.is_open ? '(Closed)' : ''}
                </option>
              ))}
            </select>
          </div>
          <div>
            <label className="block text-xs text-slate-500 mb-1">Check-In</label>
            <input
              type="date"
              value={checkInDate}
              onChange={(e) => setCheckInDate(e.target.value)}
              className="w-full text-sm border border-slate-200 rounded-md px-2.5 py-1.5"
            />
          </div>
          <div>
            <label className="block text-xs text-slate-500 mb-1">Check-Out</label>
            <input
              type="date"
              value={checkOutDate}
              onChange={(e) => setCheckOutDate(e.target.value)}
              className="w-full text-sm border border-slate-200 rounded-md px-2.5 py-1.5"
            />
          </div>
          <div>
            <label className="block text-xs text-slate-500 mb-1">Guests</label>
            <input
              type="number"
              min={1}
              value={guestCount}
              onChange={(e) => setGuestCount(Number(e.target.value))}
              className="w-full text-sm border border-slate-200 rounded-md px-2.5 py-1.5"
            />
          </div>
        </div>

        <div>
          <label className="block text-xs text-slate-500 mb-1.5">
            Available Rooms for Selected Dates ({availableRooms.length} free)
          </label>
          <div className="flex flex-wrap gap-2">
            {availableRooms.slice(0, 18).map((rm) => {
              const chosen = selectedRooms.includes(rm.room_number);
              return (
                <button
                  type="button"
                  key={rm.room_number}
                  onClick={() => toggleRoom(rm.room_number)}
                  className={`px-2.5 py-1 rounded-md text-xs border transition-colors ${
                    chosen
                      ? 'bg-slate-900 text-white border-slate-900'
                      : 'bg-slate-50 text-slate-700 border-slate-200 hover:bg-slate-100'
                  }`}
                >
                  #{rm.room_number} · {rm.type_name} (Cap {rm.capacity})
                </button>
              );
            })}
          </div>
        </div>

        <button
          type="submit"
          className="px-4 py-2 rounded-md bg-slate-900 text-white text-sm font-medium hover:bg-slate-800"
        >
          Create Reservation
        </button>
      </form>

      {feedback && (
        <div className="p-3 rounded-md bg-emerald-50 border border-emerald-200 text-xs text-emerald-800">
          {feedback}
        </div>
      )}
      {error && (
        <div className="p-3 rounded-md bg-rose-50 border border-rose-200 text-xs text-rose-800">
          {error}
        </div>
      )}

      <div className="bg-white border border-slate-200 rounded-lg overflow-hidden">
        <div className="px-5 py-4 border-b border-slate-200 flex items-center justify-between">
          <h2 className="text-sm font-semibold text-slate-900">Reservations</h2>
          <select
            value={statusFilter}
            onChange={(e) => setStatusFilter(e.target.value)}
            className="text-xs border border-slate-200 rounded-md px-2.5 py-1.5 bg-white"
          >
            <option value="All">All Statuses</option>
            <option value="Confirmed">Confirmed</option>
            <option value="Checked-In">Checked-In</option>
            <option value="Checked-Out">Checked-Out</option>
            <option value="Cancelled">Cancelled</option>
            <option value="No-Show">No-Show</option>
          </select>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-sm text-left">
            <thead className="bg-slate-50 text-xs text-slate-500 border-b border-slate-200">
              <tr>
                <th className="px-4 py-2.5 font-medium">ID</th>
                <th className="px-4 py-2.5 font-medium">Guest</th>
                <th className="px-4 py-2.5 font-medium">Rooms</th>
                <th className="px-4 py-2.5 font-medium">Dates</th>
                <th className="px-4 py-2.5 font-medium">Channel</th>
                <th className="px-4 py-2.5 font-medium">Status</th>
                <th className="px-4 py-2.5 font-medium">Actions</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {reservations.map((r) => (
                <tr key={r.reservation_id} className="hover:bg-slate-50">
                  <td className="px-4 py-2.5 font-medium">#{r.reservation_id}</td>
                  <td className="px-4 py-2.5">{r.guest_name}</td>
                  <td className="px-4 py-2.5 text-slate-600">{r.rooms}</td>
                  <td className="px-4 py-2.5 text-slate-600">
                    {r.check_in_date.slice(0, 10)} → {r.check_out_date.slice(0, 10)}
                  </td>
                  <td className="px-4 py-2.5 text-slate-600">{r.channel_name}</td>
                  <td className="px-4 py-2.5">
                    <span className="px-2 py-0.5 rounded-full text-xs border border-slate-200 bg-slate-50">
                      {r.status}
                    </span>
                  </td>
                  <td className="px-4 py-2.5 space-x-2">
                    {r.status === 'Confirmed' && (
                      <>
                        <button
                          onClick={() => handleCheckIn(r.reservation_id)}
                          className="text-xs text-slate-900 font-medium underline"
                        >
                          Check In
                        </button>
                        <button
                          onClick={() => handleCancel(r.reservation_id)}
                          className="text-xs text-rose-700 underline"
                        >
                          Cancel
                        </button>
                      </>
                    )}
                    {r.status === 'Checked-In' && (
                      <button
                        onClick={() => handleCheckOut(r.reservation_id)}
                        className="text-xs text-emerald-700 font-medium underline"
                      >
                        Check Out & Invoice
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
