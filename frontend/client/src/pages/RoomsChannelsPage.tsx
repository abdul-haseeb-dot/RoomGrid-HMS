import React, { useEffect, useState } from 'react';
import { api } from '../services/api';
import { BookingChannel, EmployeePublic, Room } from '../types/hms';

interface Props {
  currentUser: EmployeePublic;
}

export const RoomsChannelsPage: React.FC<Props> = ({ currentUser }) => {
  const [rooms, setRooms] = useState<Room[]>([]);
  const [channels, setChannels] = useState<BookingChannel[]>([]);
  const [error, setError] = useState<string | null>(null);
  const [message, setMessage] = useState<string | null>(null);

  const loadData = async () => {
    const res = await api.getRoomsOverview();
    setRooms(res.rooms);
    setChannels(res.channels);
  };

  useEffect(() => {
    loadData();
  }, []);

  const handleRoomStatus = async (roomNum: string, status: Room['status']) => {
    setError(null);
    setMessage(null);
    try {
      await api.updateRoomStatus(roomNum, status, currentUser.employee_id);
      setMessage(`Room ${roomNum} updated to ${status}.`);
      await loadData();
    } catch (err) {
      setError((err as Error).message);
    }
  };

  const handleChannelToggle = async (ch: BookingChannel) => {
    setError(null);
    setMessage(null);
    try {
      await api.toggleChannel(ch.channel_id, !ch.is_open, currentUser.employee_id);
      setMessage(`Channel ${ch.channel_name} is now ${!ch.is_open ? 'Open' : 'Closed'}.`);
      await loadData();
    } catch (err) {
      setError((err as Error).message);
    }
  };

  return (
    <div className="space-y-6">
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

      <div className="bg-white border border-slate-200 rounded-lg p-5 space-y-3">
        <div className="flex items-center justify-between">
          <h2 className="text-sm font-semibold text-slate-900">Booking Channels (BR8: sp_toggle_online_channel)</h2>
          <span className="text-xs text-slate-500">Only online channels can be closed by a Manager</span>
        </div>
        <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-3">
          {channels.map((ch) => (
            <div key={ch.channel_id} className="border border-slate-200 rounded-md p-3.5 flex items-center justify-between">
              <div>
                <div className="text-sm font-medium text-slate-900">{ch.channel_name}</div>
                <div className="text-xs text-slate-500">{ch.is_online ? 'Online' : 'Offline (Always Open)'}</div>
              </div>
              {ch.is_online ? (
                <button
                  onClick={() => handleChannelToggle(ch)}
                  className={`px-2.5 py-1 rounded text-xs font-medium border ${
                    ch.is_open
                      ? 'bg-emerald-50 text-emerald-700 border-emerald-200'
                      : 'bg-rose-50 text-rose-700 border-rose-200'
                  }`}
                >
                  {ch.is_open ? 'Open' : 'Closed'}
                </button>
              ) : (
                <span className="px-2.5 py-1 rounded text-xs bg-slate-100 text-slate-600">Open</span>
              )}
            </div>
          ))}
        </div>
      </div>

      <div className="bg-white border border-slate-200 rounded-lg overflow-hidden">
        <div className="px-5 py-4 border-b border-slate-200">
          <h2 className="text-sm font-semibold text-slate-900">Room Inventory (sp_set_room_status)</h2>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-sm text-left">
            <thead className="bg-slate-50 text-xs text-slate-500 border-b border-slate-200">
              <tr>
                <th className="px-4 py-2.5 font-medium">Room #</th>
                <th className="px-4 py-2.5 font-medium">Type</th>
                <th className="px-4 py-2.5 font-medium">Floor</th>
                <th className="px-4 py-2.5 font-medium">Capacity</th>
                <th className="px-4 py-2.5 font-medium">Base Rate</th>
                <th className="px-4 py-2.5 font-medium">Status</th>
                <th className="px-4 py-2.5 font-medium">Update Status</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {rooms.map((rm) => (
                <tr key={rm.room_number} className="hover:bg-slate-50">
                  <td className="px-4 py-2.5 font-medium">{rm.room_number}</td>
                  <td className="px-4 py-2.5">{rm.type_name}</td>
                  <td className="px-4 py-2.5 text-slate-600">{rm.floor_no}</td>
                  <td className="px-4 py-2.5 text-slate-600">{rm.capacity}</td>
                  <td className="px-4 py-2.5 text-slate-600">PKR {Number(rm.base_rate).toLocaleString()}</td>
                  <td className="px-4 py-2.5">
                    <span className="px-2 py-0.5 rounded-full text-xs border border-slate-200 bg-slate-50">
                      {rm.status}
                    </span>
                  </td>
                  <td className="px-4 py-2.5 space-x-2">
                    {(['Available', 'Cleaning', 'Maintenance'] as const).map((st) => (
                      <button
                        key={st}
                        disabled={rm.status === 'Occupied' || rm.status === st}
                        onClick={() => handleRoomStatus(rm.room_number, st)}
                        className="text-xs text-slate-700 underline disabled:opacity-30 disabled:no-underline"
                      >
                        {st}
                      </button>
                    ))}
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
