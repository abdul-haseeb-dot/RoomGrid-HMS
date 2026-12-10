-- =====================================================================
-- Hotel Management System: remove ALL data, keep the structure
--
-- Empties every table and restarts every SERIAL counter at 1. Tables,
-- constraints, indexes, views, functions, procedures and triggers are all kept.
-- Afterwards you can load 03_seed.sql again.
--
-- WARNING: this deletes every row, including the audit log. Only use it on a
-- development / demo database, never on real hotel data.
--
-- How it works: the audit log and the guest / employee tables are protected
-- against TRUNCATE by triggers (BR3, BR16). This script switches exactly those
-- three triggers off, truncates, and switches them back on. It is one
-- transaction, so if anything fails nothing changes and the protection stays on.
-- (Needs to be run by the owner of the tables, e.g. the user that ran 01_schema.sql.)
-- =====================================================================

BEGIN;

ALTER TABLE guest     DISABLE TRIGGER trg_prevent_truncate_guest;
ALTER TABLE employee  DISABLE TRIGGER trg_prevent_truncate_employee;
ALTER TABLE audit_log DISABLE TRIGGER trg_protect_audit_log_truncate;

-- One statement lists every table, so the foreign keys between them do not
-- block it and CASCADE is not needed. RESTART IDENTITY resets all SERIAL ids.
TRUNCATE TABLE
    payment,
    invoice,
    reservation_room,
    reservation,
    attendance,
    audit_log,
    room,
    room_type,
    booking_channel,
    guest,
    employee,
    department,
    staff_role
RESTART IDENTITY;

ALTER TABLE guest     ENABLE TRIGGER trg_prevent_truncate_guest;
ALTER TABLE employee  ENABLE TRIGGER trg_prevent_truncate_employee;
ALTER TABLE audit_log ENABLE TRIGGER trg_protect_audit_log_truncate;

COMMIT;
