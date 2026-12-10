const express = require('express');
const bcrypt = require('bcryptjs');
const pool = require('../db');

const router = express.Router();

// List active staff for quick login / role demo
router.get('/employees', async (_req, res, next) => {
  try {
    const { rows } = await pool.query(
      `SELECT employee_id, full_name, role_name, department_name, username, is_active
       FROM v_employee_public
       WHERE is_active = TRUE
       ORDER BY employee_id`
    );
    res.json(rows);
  } catch (err) {
    next(err);
  }
});

// Login by username (verifies password_hash if password provided, or allows demo selection)
router.post('/login', async (req, res, next) => {
  try {
    const { username, password } = req.body;
    const { rows } = await pool.query(
      `SELECT e.employee_id, e.full_name, e.username, e.password_hash, e.is_active,
              sr.role_name, d.department_name
       FROM employee e
       JOIN staff_role sr ON sr.role_id = e.role_id
       JOIN department d ON d.department_id = e.department_id
       WHERE e.username = $1`,
      [username]
    );
    if (!rows.length) {
      return res.status(401).json({ error: 'Invalid username' });
    }
    const emp = rows[0];
    if (!emp.is_active) {
      return res.status(403).json({ error: 'BR3: Account is deactivated' });
    }
    if (password && password !== 'demo') {
      const valid = await bcrypt.compare(password, emp.password_hash).catch(() => false);
      if (!valid) {
        return res.status(401).json({ error: 'Invalid password' });
      }
    }
    res.json({
      employee_id: emp.employee_id,
      full_name: emp.full_name,
      username: emp.username,
      role_name: emp.role_name,
      department_name: emp.department_name,
    });
  } catch (err) {
    next(err);
  }
});

module.exports = router;
