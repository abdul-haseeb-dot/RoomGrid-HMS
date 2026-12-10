import React, { useEffect, useState } from 'react';
import { api } from '../services/api';
import { AttendanceSummary, ChannelRevenueReport, RoomOccupancyReport } from '../types/hms';

export const DashboardPage: React.FC = () => {
  const [attSummary, setAttSummary] = useState<AttendanceSummary | null>(null);
  const [occupancy, setOccupancy] = useState<RoomOccupancyReport[]>([]);
  const [channelRev, setChannelRev] = useState<ChannelRevenueReport[]>([]);

  useEffect(() => {
    api.getAttendance().then((d) => setAttSummary(d.summary));
    api.getRoomsOverview().then((d) => {
      setOccupancy(d.occupancy);
      setChannelRev(d.channel_revenue);
    });
  }, []);

  const totalRooms = occupancy.reduce((s, r) => s + Number(r.total_rooms), 0);
  const occupiedRooms = occupancy.reduce((s, r) => s + Number(r.occupied_rooms), 0);
  const availableRooms = occupancy.reduce((s, r) => s + Number(r.available_rooms), 0);
  const totalCollected = channelRev.reduce((s, c) => s + Number(c.total_collected), 0);

  return (
    <div className="space-y-6">
      <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-4 gap-4">
        <div className="bg-white border border-slate-200 rounded-lg p-5">
          <div className="text-xs font-medium text-slate-500">Total Rooms</div>
          <div className="text-2xl font-semibold text-slate-900 mt-1">{totalRooms}</div>
          <div className="text-xs text-slate-500 mt-1">{availableRooms} available · {occupiedRooms} occupied</div>
        </div>
        <div className="bg-white border border-slate-200 rounded-lg p-5">
          <div className="text-xs font-medium text-slate-500">Staff Present Today</div>
          <div className="text-2xl font-semibold text-slate-900 mt-1">
            {attSummary ? attSummary.present_today + attSummary.late_today : '—'}
          </div>
          <div className="text-xs text-slate-500 mt-1">
            {attSummary ? `${attSummary.late_today} late · ${attSummary.absent_today} absent` : ''}
          </div>
        </div>
        <div className="bg-white border border-slate-200 rounded-lg p-5">
          <div className="text-xs font-medium text-slate-500">Active Staff</div>
          <div className="text-2xl font-semibold text-slate-900 mt-1">{attSummary?.total_employees ?? '—'}</div>
          <div className="text-xs text-slate-500 mt-1">Across 6 hotel departments</div>
        </div>
        <div className="bg-white border border-slate-200 rounded-lg p-5">
          <div className="text-xs font-medium text-slate-500">Collected Revenue</div>
          <div className="text-2xl font-semibold text-slate-900 mt-1">
            PKR {totalCollected.toLocaleString()}
          </div>
          <div className="text-xs text-slate-500 mt-1">From v_channel_revenue_report</div>
        </div>
      </div>

      <div className="grid grid-cols-1 lg:grid-cols-2 gap-6">
        <div className="bg-white border border-slate-200 rounded-lg overflow-hidden">
          <div className="px-5 py-4 border-b border-slate-200">
            <h2 className="text-sm font-semibold text-slate-900">Room Occupancy (v_room_occupancy_report)</h2>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full text-sm text-left">
              <thead className="bg-slate-50 text-xs text-slate-500 border-b border-slate-200">
                <tr>
                  <th className="px-4 py-2.5 font-medium">Room Type</th>
                  <th className="px-4 py-2.5 font-medium">Total</th>
                  <th className="px-4 py-2.5 font-medium">Avail</th>
                  <th className="px-4 py-2.5 font-medium">Occupied</th>
                  <th className="px-4 py-2.5 font-medium">Cleaning</th>
                  <th className="px-4 py-2.5 font-medium">Maint</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {occupancy.map((row) => (
                  <tr key={row.room_type_id} className="hover:bg-slate-50">
                    <td className="px-4 py-2.5 font-medium text-slate-900">{row.type_name}</td>
                    <td className="px-4 py-2.5 text-slate-600">{row.total_rooms}</td>
                    <td className="px-4 py-2.5 text-emerald-700">{row.available_rooms}</td>
                    <td className="px-4 py-2.5 text-slate-800">{row.occupied_rooms}</td>
                    <td className="px-4 py-2.5 text-amber-700">{row.cleaning_rooms}</td>
                    <td className="px-4 py-2.5 text-rose-700">{row.maintenance_rooms}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>

        <div className="bg-white border border-slate-200 rounded-lg overflow-hidden">
          <div className="px-5 py-4 border-b border-slate-200">
            <h2 className="text-sm font-semibold text-slate-900">Channel Revenue (v_channel_revenue_report)</h2>
          </div>
          <div className="overflow-x-auto">
            <table className="w-full text-sm text-left">
              <thead className="bg-slate-50 text-xs text-slate-500 border-b border-slate-200">
                <tr>
                  <th className="px-4 py-2.5 font-medium">Channel</th>
                  <th className="px-4 py-2.5 font-medium">Bookings</th>
                  <th className="px-4 py-2.5 font-medium">Completed</th>
                  <th className="px-4 py-2.5 font-medium">Collected</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {channelRev.map((ch) => (
                  <tr key={ch.channel_id} className="hover:bg-slate-50">
                    <td className="px-4 py-2.5 font-medium text-slate-900">{ch.channel_name}</td>
                    <td className="px-4 py-2.5 text-slate-600">{ch.total_reservations}</td>
                    <td className="px-4 py-2.5 text-slate-600">{ch.completed_stays}</td>
                    <td className="px-4 py-2.5 font-medium text-slate-900">
                      PKR {Number(ch.total_collected).toLocaleString()}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      </div>
    </div>
  );
};
