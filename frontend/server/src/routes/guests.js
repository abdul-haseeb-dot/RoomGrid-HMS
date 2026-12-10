const express = require('express');
const pool = require('../db');

const router = express.Router();

// Read from masked guest directory view (BR2)
router.get('/', async (_req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT guest_id, full_name, id_type, masked_id_number, phone, email, loyalty_status, is_active
       FROM v_guest_public
       ORDER BY guest_id DESC
       LIMIT 150`
    );
    res.json(rows);
  } catch (err) {
    next(err);
  }
});

// Register new guest
router.post('/', async (req, res, next) => {
  try {
    const { full_name, id_type, id_number, phone, email, home_address, loyalty_status } = req.body;
    const { rows } = await pool.query(
      `INSERT INTO guest (full_name, id_type, id_number, phone, email, home_address, loyalty_status)
       VALUES ($1, $2, $3, $4, $5, $6, $7)
       RETURNING guest_id, full_name, id_type, phone, email, loyalty_status, is_active`,
      [full_name, id_type, id_number, phone, email || null, home_address || null, loyalty_status || 'None']
    );
    res.status(201).json(rows[0]);
  } catch (err) {
    next(err);
  }
});

// Soft-deactivate guest (BR3)
router.patch('/:id/deactivate', async (req, res, next) => {
  try {
    const { rows } = await pool.query(
      `UPDATE guest SET is_active = FALSE WHERE guest_id = $1 RETURNING guest_id, is_active`,
      [Number(req.params.id)]
    );
    res.json(rows[0]);
  } catch (err) {
    next(err);
  }
});

module.exports = router;
