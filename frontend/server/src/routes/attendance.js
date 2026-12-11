const express = require('express');
const pool = require('../db');

const router = express.Router();

// Infer hotel shift (Morning 07:00, Evening 15:00, Night 23:00) and status (15-min grace)
function inferShiftAndStatus(now = new Date()) {
  const hour = now.getHours();
  const min = now.getMinutes();
  const totalMins = hour * 60 + min;

  let shift_type = 'Morning';
  let shiftStartMins = 7 * 60;

  if (totalMins >= 14 * 60 && totalMins < 22 * 60) {
    shift_type = 'Evening';
    shiftStartMins = 15 * 60;
  } else if (totalMins >= 22 * 60 || totalMins < 6 * 60) {
    shift_type = 'Night';
    shiftStartMins = totalMins >= 22 * 60 ? 23 * 60 : -60;
  }

  const status = totalMins <= shiftStartMins + 15 ? 'Present' : 'Late';
  return { shift_type, status };
}

// Get attendance summary + logs
router.get('/', async (req, res, next) => {
  try {
    const { date, employee_id, status } = req.query;
    const targetDate = date || new Date().toLocaleDateString('en-CA');

    const summaryRes = await pool.query(
      `SELECT
         CAST((SELECT COUNT(*) FROM employee WHERE is_active = TRUE) AS INT) AS total_employees,
         CAST(COALESCE(SUM(CASE WHEN a.status = 'Present' THEN 1 ELSE 0 END), 0) AS INT) AS present_today,
         CAST(COALESCE(SUM(CASE WHEN a.status = 'Late'    THEN 1 ELSE 0 END), 0) AS INT) AS late_today,  
         CAST(COALESCE(SUM(CASE WHEN a.status = 'Absent'  THEN 1 ELSE 0 END), 0) AS INT) AS absent_today
       FROM attendance a
       WHERE a.work_date = $1`,
      [targetDate]
    );

    const params = [];
    const where = [];
    if (date) {
      params.push(date);
      where.push(`a.work_date = $${params.length}`);
    }
    if (employee_id) {
      params.push(Number(employee_id));
      where.push(`a.employee_id = $${params.length}`);
    }
    if (status) {
      params.push(status);
      where.push(`a.status = $${params.length}`);
    }

    const whereSql = where.length ? `WHERE ${where.join(' AND ')}` : '';
    const logsRes = await pool.query(
      `SELECT a.attendance_id, a.employee_id, e.full_name, sr.role_name, d.department_name,
              a.work_date, a.shift_type, a.clock_in, a.clock_out, a.status
       FROM attendance a
       JOIN employee e ON e.employee_id = a.employee_id
       JOIN staff_role sr ON sr.role_id = e.role_id
       JOIN department d ON d.department_id = e.department_id
       ${whereSql}
       ORDER BY a.work_date DESC, a.clock_in DESC NULLS LAST
       LIMIT 150`,
      params
    );

    res.json({ summary: summaryRes.rows[0], logs: logsRes.rows });
  } catch (err) {
    next(err);
  }
});

// One-click Clock In (auto-captures timestamp, infers shift & status)
router.post('/clock-in', async (req, res, next) => {
  try {
    const { employee_id } = req.body;
    const now = new Date();
    const workDate = now.toLocaleDateString('en-CA');
    const { shift_type, status } = inferShiftAndStatus(now);

    const { rows } = await pool.query(
      `INSERT INTO attendance (employee_id, work_date, shift_type, clock_in, status)
       VALUES ($1, $2, $3, $4, $5)
       RETURNING *`,
      [employee_id, workDate, shift_type, now, status]
    );
    res.status(201).json(rows[0]);
  } catch (err) {
    next(err);
  }
});

// One-click Clock Out (auto-captures timestamp; DB CHECK verifies clock_out > clock_in)
router.post('/clock-out', async (req, res, next) => {
  try {
    const { employee_id } = req.body;
    const now = new Date();
    const workDate = now.toLocaleDateString('en-CA');

    const { rows } = await pool.query(
      `UPDATE attendance
       SET clock_out = $1
       WHERE employee_id = $2 AND work_date = $3 AND clock_in IS NOT NULL AND clock_out IS NULL
       RETURNING *`,
      [now, employee_id, workDate]
    );
    if (!rows.length) {
      return res.status(400).json({ error: 'No active clock-in found for today.' });
    }
    res.json(rows[0]);
  } catch (err) {
    next(err);
  }
});

module.exports = router;
