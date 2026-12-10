const express = require('express');
const pool = require('../db');

const router = express.Router();

// List invoices from v_invoice_summary + payment history
router.get('/', async (_req, res, next) => {
  try {
    const [invoicesRes, paymentsRes] = await Promise.all([
      pool.query(
        `SELECT vis.*, g.full_name AS guest_name
         FROM v_invoice_summary vis
         JOIN reservation r ON r.reservation_id = vis.reservation_id
         JOIN guest g ON g.guest_id = r.guest_id
         ORDER BY vis.invoice_id DESC
         LIMIT 100`
      ),
      pool.query(
        `SELECT p.*
         FROM payment p
         ORDER BY p.payment_date DESC
         LIMIT 150`
      ),
    ]);
    res.json({ invoices: invoicesRes.rows, payments: paymentsRes.rows });
  } catch (err) {
    next(err);
  }
});

// Record payment (DB triggers enforce BR13 Bank=Credit Card and BR14 total cap)
router.post('/payments', async (req, res, next) => {
  try {
    const { invoice_id, amount, payment_method, reference_no } = req.body;
    const { rows } = await pool.query(
      `INSERT INTO payment (invoice_id, amount, payment_method, reference_no)
       VALUES ($1, $2, $3, $4)
       RETURNING *`,
      [Number(invoice_id), Number(amount), payment_method, reference_no || null]
    );
    res.status(201).json(rows[0]);
  } catch (err) {
    next(err);
  }
});

module.exports = router;
