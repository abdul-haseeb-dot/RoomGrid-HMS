const express = require('express');
const pool = require('../db');

const router = express.Router();

// Read immutable audit log (BR16) and public staff directory (BR2)
router.get('/audit-logs', async (_req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT al.log_id, al.employee_id, e.full_name AS employee_name,
              al.action_type, al.table_name, al.record_id, al.action_time, al.details
       FROM audit_log al
       LEFT JOIN employee e ON e.employee_id = al.employee_id
       ORDER BY al.log_id DESC
       LIMIT 150`
    );
    res.json(rows);
  } catch (err) {
    next(err);
  }
});

router.get('/staff', async (_req, res, next) => {
  try {
    const { rows } = await pool.query('SELECT * FROM v_employee_public ORDER BY employee_id');
    res.json(rows);
  } catch (err) {
    next(err);
  }
});

router.patch('/staff/:id/deactivate', async (req, res, next) => {
  try {
    const { rows } = await pool.query(
      'UPDATE employee SET is_active = FALSE WHERE employee_id = $1 RETURNING employee_id, is_active',
      [Number(req.params.id)]
    );
    res.json(rows[0]);
  } catch (err) {
    next(err);
  }
});

module.exports = router;
