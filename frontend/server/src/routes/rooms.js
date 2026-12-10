const express = require('express');
const pool = require('../db');

const router = express.Router();

// All rooms + types + occupancy summary view
router.get('/', async (_req, res, next) => {
  try {
    const [roomsRes, summaryRes, channelsRes, revenueRes] = await Promise.all([
      pool.query(
        `SELECT rm.room_number, rm.floor_no, rm.status,
                rt.room_type_id, rt.type_name, rt.capacity, rt.base_rate, rt.bed_type
         FROM room rm
         JOIN room_type rt ON rt.room_type_id = rm.room_type_id
         ORDER BY rm.room_number`
      ),
      pool.query('SELECT * FROM v_room_occupancy_report'),
      pool.query('SELECT * FROM booking_channel ORDER BY channel_id'),
      pool.query('SELECT * FROM v_channel_revenue_report'),
    ]);
    res.json({
      rooms: roomsRes.rows,
      occupancy: summaryRes.rows,
      channels: channelsRes.rows,
      channel_revenue: revenueRes.rows,
    });
  } catch (err) {
    next(err);
  }
});

// Available rooms for date range (filters out Maintenance & overlapping Confirmed/Checked-In)
router.get('/available', async (req, res, next) => {
  try {
    const { check_in, check_out } = req.query;
    const { rows } = await pool.query(
      `SELECT rm.room_number, rm.floor_no, rm.status,
              rt.type_name, rt.capacity, rt.base_rate, rt.bed_type
       FROM room rm
       JOIN room_type rt ON rt.room_type_id = rm.room_type_id
       WHERE rm.status <> 'Maintenance'
         AND NOT EXISTS (
           SELECT 1
           FROM reservation_room rr
           JOIN reservation r ON r.reservation_id = rr.reservation_id
           WHERE rr.room_number = rm.room_number
             AND r.status IN ('Confirmed', 'Checked-In')
             AND $1::DATE < r.check_out_date
             AND $2::DATE > r.check_in_date
         )
       ORDER BY rm.room_number`,
      [check_in, check_out]
    );
    res.json(rows);
  } catch (err) {
    next(err);
  }
});

// Update room status via sp_set_room_status
router.patch('/:roomNumber/status', async (req, res, next) => {
  try {
    const { status, employee_id } = req.body;
    await pool.query('CALL sp_set_room_status($1, $2, $3)', [req.params.roomNumber, status, employee_id]);
    res.json({ message: 'Room status updated' });
  } catch (err) {
    next(err);
  }
});

// Toggle online booking channel via sp_toggle_online_channel
router.patch('/channels/:channelId', async (req, res, next) => {
  try {
    const { is_open, employee_id } = req.body;
    await pool.query('CALL sp_toggle_online_channel($1, $2, $3)', [
      Number(req.params.channelId),
      Boolean(is_open),
      employee_id,
    ]);
    res.json({ message: 'Channel status updated' });
  } catch (err) {
    next(err);
  }
});

// Auto-close online channels if full via sp_close_online_channels_if_full
router.post('/channels/auto-close', async (req, res, next) => {
  try {
    const { check_in, check_out, employee_id } = req.body;
    await pool.query('CALL sp_close_online_channels_if_full($1, $2, $3)', [
      check_in,
      check_out,
      employee_id || null,
    ]);
    res.json({ message: 'Checked occupancy and updated online channels if full' });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
