const express = require('express');
const cors = require('cors');
require('dotenv').config();

const authRoutes = require('./routes/auth');
const attendanceRoutes = require('./routes/attendance');
const reservationRoutes = require('./routes/reservations');
const roomRoutes = require('./routes/rooms');
const guestRoutes = require('./routes/guests');
const billingRoutes = require('./routes/billing');
const adminRoutes = require('./routes/admin');

const app = express();
app.use(cors());
app.use(express.json());

app.get('/api/health', (_req, res) => {
  res.json({ status: 'ok', service: 'RoomGrid HMS API' });
});

app.use('/api/auth', authRoutes);
app.use('/api/attendance', attendanceRoutes);
app.use('/api/reservations', reservationRoutes);
app.use('/api/rooms', roomRoutes);
app.use('/api/guests', guestRoutes);
app.use('/api/billing', billingRoutes);
app.use('/api/admin', adminRoutes);

app.use((err, _req, res, _next) => {
  console.error(err);
  res.status(400).json({ error: err.message || 'Database request failed' });
});

const PORT = process.env.PORT || 5000;
app.listen(PORT, () => {
  console.log(`RoomGrid HMS server running on http://localhost:${PORT}`);
});
