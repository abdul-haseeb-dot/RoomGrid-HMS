const express = require('express');
const pool = require('../db');

const router = express.Router();

// List reservations with guest, channel, and assigned rooms
router.get('/', async (req, res, next) => {
  try {
    const { status } = req.query;
    const params = [];
    let whereSql = '';
    if (status && status !== 'All') {
      params.push(status);
      whereSql = `WHERE r.status = $1`;
    }

    const { rows } = await pool.query(
      `SELECT r.reservation_id, r.guest_id, g.full_name AS guest_name,
              r.channel_id, bc.channel_name, bc.is_online,
              r.employee_id, e.full_name AS employee_name,
              r.check_in_date, r.check_out_date, r.guest_count,
              r.arriving_from, r.destination, r.status, r.created_at, r.cancelled_at,
              COALESCE(STRING_AGG(rr.room_number, ', ' ORDER BY rr.room_number), '') AS rooms
       FROM reservation r
       JOIN guest g ON g.guest_id = r.guest_id
       JOIN booking_channel bc ON bc.channel_id = r.channel_id
       LEFT JOIN employee e ON e.employee_id = r.employee_id
       LEFT JOIN reservation_room rr ON rr.reservation_id = r.reservation_id
       ${whereSql}
       GROUP BY r.reservation_id, g.full_name, bc.channel_name, bc.is_online, e.full_name
       ORDER BY r.reservation_id DESC
       LIMIT 100`,
      params
    );
    res.json(rows);
  } catch (err) {
    next(err);
  }
});

// Create single or multi-room reservation using sp_create_reservation + sp_add_reservation_room
router.post('/', async (req, res, next) => {
  const client = await pool.connect();
  try {
    const {
      guest_id,
      channel_id,
      employee_id,
      check_in_date,
      check_out_date,
      guest_count,
      room_numbers,
    } = req.body;

    if (!Array.isArray(room_numbers) || room_numbers.length === 0) {
      return res.status(400).json({ error: 'BR6: Select at least one room.' });
    }

    const chRes = await client.query('SELECT is_online FROM booking_channel WHERE channel_id = $1', [channel_id]);
    const isOnline = chRes.rows[0]?.is_online;
    const effectiveEmployeeId = isOnline ? null : employee_id;

    await client.query('BEGIN');

    // Start with guest_count = 1 if multi-room so sp_create_reservation succeeds before extra rooms are added
    const initialGuests = room_numbers.length > 1 ? 1 : Number(guest_count);
    const spRes = await client.query(
      'CALL sp_create_reservation($1, $2, $3, $4, $5, $6, $7, NULL)',
      [guest_id, channel_id, effectiveEmployeeId, check_in_date, check_out_date, initialGuests, room_numbers[0]]
    );
    const reservationId = spRes.rows[0].p_reservation_id;

    for (let i = 1; i < room_numbers.length; i++) {
      await client.query('CALL sp_add_reservation_room($1, $2)', [reservationId, room_numbers[i]]);
    }

    if (room_numbers.length > 1) {
      await client.query('UPDATE reservation SET guest_count = $1 WHERE reservation_id = $2', [
        Number(guest_count),
        reservationId,
      ]);
    }

    await client.query('COMMIT');
    res.status(201).json({ reservation_id: reservationId });
  } catch (err) {
    await client.query('ROLLBACK');
    next(err);
  } finally {
    client.release();
  }
});

// Check-In via sp_check_in
router.post('/:id/check-in', async (req, res, next) => {
  try {
    const { employee_id, arriving_from, destination } = req.body;
    await pool.query('CALL sp_check_in($1, $2, $3, $4)', [
      Number(req.params.id),
      employee_id,
      arriving_from,
      destination,
    ]);
    res.json({ message: 'Guest checked in successfully' });
  } catch (err) {
    next(err);
  }
});

// Check-Out & Invoice via sp_check_out_and_invoice
router.post('/:id/check-out', async (req, res, next) => {
  try {
    const { employee_id, tax_percent, discount_source, discount_percent } = req.body;
    const { rows } = await pool.query(
      'CALL sp_check_out_and_invoice($1, $2, $3, NULL, $4, $5)',
      [
        Number(req.params.id),
        employee_id,
        Number(tax_percent ?? 15),
        discount_source || null,
        Number(discount_percent || 0),
      ]
    );
    res.json({ invoice_id: rows[0].p_invoice_id, message: 'Checked out & invoice generated' });
  } catch (err) {
    next(err);
  }
});

// Cancel via sp_cancel_reservation
router.post('/:id/cancel', async (req, res, next) => {
  try {
    const { employee_id } = req.body;
    await pool.query('CALL sp_cancel_reservation($1, $2)', [Number(req.params.id), employee_id || null]);
    res.json({ message: 'Reservation cancelled' });
  } catch (err) {
    next(err);
  }
});

// Mark No-Show via sp_mark_no_show
router.post('/:id/no-show', async (req, res, next) => {
  try {
    const { employee_id } = req.body;
    await pool.query('CALL sp_mark_no_show($1, $2)', [Number(req.params.id), employee_id]);
    res.json({ message: 'Reservation marked as No-Show' });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
