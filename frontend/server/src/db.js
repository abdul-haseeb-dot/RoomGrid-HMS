const { Pool, types } = require('pg');
require('dotenv').config();

// Keep PostgreSQL DATE (OID 1082) as 'YYYY-MM-DD' instead of converting to UTC Date
types.setTypeParser(1082, (val) => val);

const pool = new Pool({
  host: process.env.PGHOST || 'localhost',
  port: Number(process.env.PGPORT || 5432),
  database: process.env.PGDATABASE || 'roomgrid_hms',
  user: process.env.PGUSER || 'postgres',
  password: process.env.PGPASSWORD || '',
});

pool.on('error', (err) => {
  console.error('Unexpected PostgreSQL pool error:', err);
});

module.exports = pool;
