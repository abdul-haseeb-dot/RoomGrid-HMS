-- =====================================================================
-- Drops every table so the schema can be rebuilt from scratch.
-- =====================================================================

DROP TABLE IF EXISTS payment          CASCADE;
DROP TABLE IF EXISTS invoice          CASCADE;
DROP TABLE IF EXISTS reservation_room CASCADE;
DROP TABLE IF EXISTS reservation      CASCADE;
DROP TABLE IF EXISTS attendance       CASCADE;
DROP TABLE IF EXISTS audit_log        CASCADE;
DROP TABLE IF EXISTS room             CASCADE;
DROP TABLE IF EXISTS guest            CASCADE;
DROP TABLE IF EXISTS employee         CASCADE;
DROP TABLE IF EXISTS booking_channel  CASCADE;
DROP TABLE IF EXISTS room_type        CASCADE;
DROP TABLE IF EXISTS department       CASCADE;
DROP TABLE IF EXISTS staff_role       CASCADE;
