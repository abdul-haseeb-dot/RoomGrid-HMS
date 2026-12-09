-- 1A. Dynamic Invoice Summary (BR12, BR14 — eliminates transitive totals)
CREATE OR REPLACE VIEW v_invoice_summary AS
WITH room_totals AS (
    SELECT
        r.reservation_id,
        (r.check_out_date - r.check_in_date) AS nights,
        COALESCE(SUM(rr.rate_applied * (r.check_out_date - r.check_in_date)), 0.00) AS subtotal
    FROM reservation r
    LEFT JOIN reservation_room rr ON rr.reservation_id = r.reservation_id
    GROUP BY r.reservation_id, r.check_out_date, r.check_in_date
),
payment_totals AS (
    SELECT
        invoice_id,
        COALESCE(SUM(amount), 0.00) AS amount_paid
    FROM payment
    GROUP BY invoice_id
),
amounts AS (
    SELECT
        i.invoice_id,
        rt.nights,
        ROUND(rt.subtotal, 2)                                    AS subtotal,
        ROUND(rt.subtotal * (i.discount_percent / 100.0), 2)     AS discount_amount,
        i.tax_percent
    FROM invoice i
    JOIN room_totals rt ON rt.reservation_id = i.reservation_id
),
totals AS (
    SELECT
        a.*,
        a.subtotal - a.discount_amount                                           AS taxable_amount,
        ROUND((a.subtotal - a.discount_amount) * (a.tax_percent / 100.0), 2)     AS tax_amount
    FROM amounts a
)
SELECT
    i.invoice_id,
    i.reservation_id,
    i.issue_date,
    t.nights,
    t.subtotal,
    i.discount_source,
    i.discount_percent,
    t.discount_amount,
    t.taxable_amount,
    i.tax_percent,
    t.tax_amount,
    t.taxable_amount + t.tax_amount AS total_amount,
    ROUND(COALESCE(pt.amount_paid, 0.00), 2) AS amount_paid,
    (t.taxable_amount + t.tax_amount) - ROUND(COALESCE(pt.amount_paid, 0.00), 2) AS balance_due,
    CASE
        WHEN t.taxable_amount + t.tax_amount = 0 THEN 'Paid'
        WHEN COALESCE(pt.amount_paid, 0.00) = 0 THEN 'Unpaid'
        WHEN COALESCE(pt.amount_paid, 0.00) < t.taxable_amount + t.tax_amount THEN 'Partial'
        ELSE 'Paid'
    END AS payment_status
FROM invoice i
JOIN totals t ON t.invoice_id = i.invoice_id
LEFT JOIN payment_totals pt ON pt.invoice_id = i.invoice_id;


-- 1B. Role-Masked Employee Directory (BR2 — hides CNIC, salary, password_hash)
CREATE OR REPLACE VIEW v_employee_public AS
SELECT
    e.employee_id,
    e.full_name,
    r.role_name,
    d.department_name,
    e.phone,
    e.hire_date,
    e.username,
    e.is_active
FROM employee e
JOIN staff_role r ON r.role_id = e.role_id
JOIN department d ON d.department_id = e.department_id;


-- 1C. Role-Masked Guest Directory (BR2 — masks full id_number)
CREATE OR REPLACE VIEW v_guest_public AS
SELECT
    guest_id,
    full_name,
    id_type,
    CONCAT(REPEAT('*', GREATEST(LENGTH(id_number) - 4, 0)), RIGHT(id_number, 4)) AS masked_id_number,
    phone,
    email,
    loyalty_status,
    is_active
FROM guest;


-- 1D. Manager Report: Current Room Occupancy & Status Overview
CREATE OR REPLACE VIEW v_room_occupancy_report AS
SELECT
    rt.room_type_id,
    rt.type_name,
    rt.capacity,
    rt.base_rate,
    COUNT(rm.room_number) AS total_rooms,
    COUNT(*) FILTER (WHERE rm.status = 'Available')   AS available_rooms,
    COUNT(*) FILTER (WHERE rm.status = 'Occupied')    AS occupied_rooms,
    COUNT(*) FILTER (WHERE rm.status = 'Cleaning')    AS cleaning_rooms,
    COUNT(*) FILTER (WHERE rm.status = 'Maintenance') AS maintenance_rooms
FROM room_type rt
LEFT JOIN room rm ON rm.room_type_id = rt.room_type_id
GROUP BY rt.room_type_id, rt.type_name, rt.capacity, rt.base_rate
ORDER BY rt.room_type_id;


-- 1E. Manager Report: Reservations & Revenue by Booking Channel 
CREATE OR REPLACE VIEW v_channel_revenue_report AS
SELECT
    bc.channel_id,
    bc.channel_name,
    bc.is_online,
    bc.is_open,
    COUNT(DISTINCT r.reservation_id) AS total_reservations,
    COUNT(DISTINCT r.reservation_id) FILTER (WHERE r.status = 'Checked-Out') AS completed_stays,
    COUNT(DISTINCT r.reservation_id) FILTER (WHERE r.status = 'Cancelled')   AS cancelled_bookings,
    COALESCE(SUM(vis.total_amount), 0.00) AS total_billed,
    COALESCE(SUM(vis.amount_paid), 0.00)  AS total_collected
FROM booking_channel bc
LEFT JOIN reservation r ON r.channel_id = bc.channel_id
LEFT JOIN v_invoice_summary vis ON vis.reservation_id = r.reservation_id
GROUP BY bc.channel_id, bc.channel_name, bc.is_online, bc.is_open
ORDER BY bc.channel_id;


-- 2. TRIGGER: Block Physical Deletion of Guests & Employees (BR3)
CREATE OR REPLACE FUNCTION fn_prevent_physical_delete()
RETURNS TRIGGER AS $$
BEGIN
    RAISE EXCEPTION 'BR3 Violation: Records in "%" cannot be physically deleted. Set is_active = FALSE to deactivate instead.',
        TG_TABLE_NAME;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_prevent_delete_guest
BEFORE DELETE ON guest
FOR EACH ROW
EXECUTE FUNCTION fn_prevent_physical_delete();

CREATE OR REPLACE TRIGGER trg_prevent_delete_employee
BEFORE DELETE ON employee
FOR EACH ROW
EXECUTE FUNCTION fn_prevent_physical_delete();

CREATE OR REPLACE TRIGGER trg_prevent_truncate_guest
BEFORE TRUNCATE ON guest
FOR EACH STATEMENT
EXECUTE FUNCTION fn_prevent_physical_delete();

CREATE OR REPLACE TRIGGER trg_prevent_truncate_employee
BEFORE TRUNCATE ON employee
FOR EACH STATEMENT
EXECUTE FUNCTION fn_prevent_physical_delete();


-- 3. TRIGGER: Channel Open, Processing Employee & Active Records (BR3, BR8, BR10)
CREATE OR REPLACE FUNCTION fn_validate_reservation_channel()
RETURNS TRIGGER AS $$
DECLARE
    v_is_online       BOOLEAN;
    v_is_open         BOOLEAN;
    v_ch_name         VARCHAR(30);
    v_guest_active    BOOLEAN;
    v_emp_active      BOOLEAN;
    v_channel_changed BOOLEAN := (TG_OP = 'INSERT');
    v_guest_changed   BOOLEAN := (TG_OP = 'INSERT');
    v_emp_changed     BOOLEAN := (TG_OP = 'INSERT');
BEGIN
    IF TG_OP = 'UPDATE' THEN
        v_channel_changed := NEW.channel_id  IS DISTINCT FROM OLD.channel_id;
        v_guest_changed   := NEW.guest_id    IS DISTINCT FROM OLD.guest_id;
        v_emp_changed     := NEW.employee_id IS DISTINCT FROM OLD.employee_id;
    END IF;

    SELECT is_online, is_open, channel_name
      INTO v_is_online, v_is_open, v_ch_name
      FROM booking_channel
     WHERE channel_id = NEW.channel_id;

    -- BR8: Reject new bookings if the online channel is closed
    IF v_channel_changed AND NOT v_is_open THEN
        RAISE EXCEPTION 'BR8 Violation: Booking channel "%" is currently closed due to high occupancy.', v_ch_name;
    END IF;

    -- BR10: Online channels must have NULL employee_id; Walk-in/Phone require an employee_id
    IF v_is_online AND NEW.employee_id IS NOT NULL THEN
        RAISE EXCEPTION 'BR10 Violation: Online booking channel "%" cannot have a processing employee.', v_ch_name;
    ELSIF NOT v_is_online AND NEW.employee_id IS NULL THEN
        RAISE EXCEPTION 'BR10 Violation: Channel "%" requires a processing employee_id.', v_ch_name;
    END IF;

    -- BR3: deactivated guests / employees cannot be attached to a (new) reservation
    IF v_guest_changed THEN
        SELECT is_active INTO v_guest_active FROM guest WHERE guest_id = NEW.guest_id;
        IF v_guest_active = FALSE THEN
            RAISE EXCEPTION 'BR3 Violation: Guest % is deactivated and cannot make reservations.', NEW.guest_id;
        END IF;
    END IF;

    IF v_emp_changed AND NEW.employee_id IS NOT NULL THEN
        SELECT is_active INTO v_emp_active FROM employee WHERE employee_id = NEW.employee_id;
        IF v_emp_active = FALSE THEN
            RAISE EXCEPTION 'BR3 Violation: Employee % is deactivated and cannot process reservations.', NEW.employee_id;
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_validate_reservation_channel
BEFORE INSERT OR UPDATE OF channel_id, employee_id, guest_id ON reservation
FOR EACH ROW
EXECUTE FUNCTION fn_validate_reservation_channel();


-- 4. TRIGGER: Prevent Overlapping Active Room Bookings (BR7)
CREATE OR REPLACE FUNCTION fn_prevent_double_booking()
RETURNS TRIGGER AS $$
DECLARE
    v_check_in  DATE;
    v_check_out DATE;
    v_status    VARCHAR(15);
    v_conflict  INT;
BEGIN
    SELECT check_in_date, check_out_date, status
      INTO v_check_in, v_check_out, v_status
      FROM reservation
     WHERE reservation_id = NEW.reservation_id;

    -- Enforce overlap checks only when the target reservation is active
    IF v_status IN ('Confirmed', 'Checked-In') THEN
        PERFORM 1 FROM room WHERE room_number = NEW.room_number FOR UPDATE;

        SELECT COUNT(*)
          INTO v_conflict
          FROM reservation_room rr
          JOIN reservation r ON r.reservation_id = rr.reservation_id
         WHERE rr.room_number = NEW.room_number
           AND rr.reservation_id <> NEW.reservation_id
           AND r.status IN ('Confirmed', 'Checked-In')
           AND v_check_in < r.check_out_date
           AND v_check_out > r.check_in_date;

        IF v_conflict > 0 THEN
            RAISE EXCEPTION 'BR7 Violation: Room % is already booked for overlapping dates (% to %).',
                NEW.room_number, v_check_in, v_check_out;
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_prevent_double_booking_resroom
BEFORE INSERT OR UPDATE ON reservation_room
FOR EACH ROW
EXECUTE FUNCTION fn_prevent_double_booking();

-- Re-check overlaps if an existing reservation's dates or status change
CREATE OR REPLACE FUNCTION fn_prevent_double_booking_on_res_update()
RETURNS TRIGGER AS $$
DECLARE
    v_conflict_room VARCHAR(10);
BEGIN
    IF NEW.status IN ('Confirmed', 'Checked-In') THEN
        PERFORM 1
           FROM room
          WHERE room_number IN (SELECT room_number
                                  FROM reservation_room
                                 WHERE reservation_id = NEW.reservation_id)
          ORDER BY room_number
            FOR UPDATE;

        SELECT rr1.room_number
          INTO v_conflict_room
          FROM reservation_room rr1
          JOIN reservation_room rr2 ON rr1.room_number = rr2.room_number
          JOIN reservation r2 ON r2.reservation_id = rr2.reservation_id
         WHERE rr1.reservation_id = NEW.reservation_id
           AND r2.reservation_id <> NEW.reservation_id
           AND r2.status IN ('Confirmed', 'Checked-In')
           AND NEW.check_in_date < r2.check_out_date
           AND NEW.check_out_date > r2.check_in_date
         LIMIT 1;

        IF v_conflict_room IS NOT NULL THEN
            RAISE EXCEPTION 'BR7 Violation: Room % conflicts with another active reservation on the updated dates.',
                v_conflict_room;
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_prevent_double_booking_reservation
BEFORE UPDATE OF check_in_date, check_out_date, status ON reservation
FOR EACH ROW
EXECUTE FUNCTION fn_prevent_double_booking_on_res_update();


-- 4B. TRIGGER: Reservation Status Transitions (BR9)
--     Allowed: Confirmed -> Checked-In | Cancelled | No-Show, and
--              Checked-In -> Checked-Out. Cancelled, No-Show and Checked-Out are final.
--     Also stamps cancelled_at automatically when a reservation is cancelled, so
--     chk_cancelled_at is satisfied even by a plain UPDATE. (BEFORE triggers run
--     before CHECK constraints are evaluated.)
CREATE OR REPLACE FUNCTION fn_validate_reservation_status()
RETURNS TRIGGER AS $$
BEGIN
    IF NEW.status IS DISTINCT FROM OLD.status THEN
        IF NOT (
               (OLD.status = 'Confirmed'  AND NEW.status IN ('Checked-In', 'Cancelled', 'No-Show'))
            OR (OLD.status = 'Checked-In' AND NEW.status = 'Checked-Out')
        ) THEN
            RAISE EXCEPTION 'BR9 Violation: Reservation % cannot change status from "%" to "%".',
                OLD.reservation_id, OLD.status, NEW.status;
        END IF;
    END IF;

    IF NEW.status = 'Cancelled' AND NEW.cancelled_at IS NULL THEN
        NEW.cancelled_at := CURRENT_TIMESTAMP;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_validate_reservation_status
BEFORE UPDATE OF status ON reservation
FOR EACH ROW
EXECUTE FUNCTION fn_validate_reservation_status();


-- 4C. TRIGGERS: Lock Invoiced Reservations (BR6, BR11)
--     v_invoice_summary calculates totals live from rate_applied and the stay
--     dates, so once an invoice exists those must not change or old invoices
--     would silently change too.
CREATE OR REPLACE FUNCTION fn_protect_invoiced_reservation()
RETURNS TRIGGER AS $$
DECLARE
    v_invoice_id INT;
BEGIN
    IF TG_TABLE_NAME = 'reservation_room' THEN
        -- covers INSERT, UPDATE and DELETE (and a row moved between reservations)
        SELECT invoice_id
          INTO v_invoice_id
          FROM invoice
         WHERE reservation_id IN (NEW.reservation_id, OLD.reservation_id)
         LIMIT 1;
    ELSE  -- reservation: only the stay dates matter
        IF NEW.check_in_date  IS NOT DISTINCT FROM OLD.check_in_date
       AND NEW.check_out_date IS NOT DISTINCT FROM OLD.check_out_date THEN
            RETURN NEW;
        END IF;
        SELECT invoice_id INTO v_invoice_id FROM invoice WHERE reservation_id = OLD.reservation_id;
    END IF;

    IF v_invoice_id IS NOT NULL THEN
        RAISE EXCEPTION 'BR11 Violation: Rooms, rates and stay dates cannot change once invoice % has been issued.',
            v_invoice_id;
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_protect_invoiced_resroom
BEFORE INSERT OR UPDATE OR DELETE ON reservation_room
FOR EACH ROW
EXECUTE FUNCTION fn_protect_invoiced_reservation();

CREATE OR REPLACE TRIGGER trg_protect_invoiced_reservation
BEFORE UPDATE OF check_in_date, check_out_date ON reservation
FOR EACH ROW
EXECUTE FUNCTION fn_protect_invoiced_reservation();


-- 5. DEFERRED CONSTRAINT TRIGGER: Room Capacity Check (BR5, BR6)
--    Deferred to COMMIT so reservation + rooms can be inserted together
CREATE OR REPLACE FUNCTION fn_check_reservation_capacity()
RETURNS TRIGGER AS $$
DECLARE
    v_res_id         INT;
    v_guest_count    INT;
    v_total_capacity INT;
    v_room_count     INT;
BEGIN
    -- FIX: when a reservation_room row is moved to another reservation, BOTH the
    -- old and the new reservation must be re-checked (OLD is NULL on INSERT,
    -- NEW is NULL on DELETE, and the WHERE drops the NULL).
    FOR v_res_id IN
        SELECT DISTINCT x
          FROM (VALUES (NEW.reservation_id), (OLD.reservation_id)) AS v(x)
         WHERE x IS NOT NULL
    LOOP
        SELECT guest_count
          INTO v_guest_count
          FROM reservation
         WHERE reservation_id = v_res_id;

        CONTINUE WHEN NOT FOUND;

        SELECT COUNT(*), COALESCE(SUM(rt.capacity), 0)
          INTO v_room_count, v_total_capacity
          FROM reservation_room rr
          JOIN room rm ON rm.room_number = rr.room_number
          JOIN room_type rt ON rt.room_type_id = rm.room_type_id
         WHERE rr.reservation_id = v_res_id;

        IF v_room_count = 0 THEN
            RAISE EXCEPTION 'BR6 Violation: Reservation % must include at least one room.', v_res_id;
        END IF;

        IF v_guest_count > v_total_capacity THEN
            RAISE EXCEPTION 'BR5 Violation: Guest count (%) exceeds total capacity (%) of reserved rooms for reservation %.',
                v_guest_count, v_total_capacity, v_res_id;
        END IF;
    END LOOP;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_check_capacity_reservation ON reservation;
CREATE CONSTRAINT TRIGGER trg_check_capacity_reservation
AFTER INSERT OR UPDATE OF guest_count ON reservation
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION fn_check_reservation_capacity();

DROP TRIGGER IF EXISTS trg_check_capacity_resroom ON reservation_room;
CREATE CONSTRAINT TRIGGER trg_check_capacity_resroom
AFTER INSERT OR UPDATE OR DELETE ON reservation_room
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION fn_check_reservation_capacity();


-- 6. TRIGGERS: Check-Out Invoice, Bank Discount & Payment Cap (BR11, BR13, BR14)

-- BR11: Invoices can only be issued for Checked-Out reservations
CREATE OR REPLACE FUNCTION fn_validate_invoice_creation()
RETURNS TRIGGER AS $$
DECLARE
    v_res_status VARCHAR(15);
BEGIN
    SELECT status
      INTO v_res_status
      FROM reservation
     WHERE reservation_id = NEW.reservation_id;

    IF v_res_status <> 'Checked-Out' THEN
        RAISE EXCEPTION 'BR11 Violation: Invoice can only be generated after check-out (reservation % status is "%").',
            NEW.reservation_id, v_res_status;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_validate_invoice_creation
BEFORE INSERT ON invoice
FOR EACH ROW
EXECUTE FUNCTION fn_validate_invoice_creation();


-- BR13 & BR14: Validate payment method against Bank discount & enforce total cap
CREATE OR REPLACE FUNCTION fn_validate_payment()
RETURNS TRIGGER AS $$
DECLARE
    v_discount_source VARCHAR(15);
    v_total_amount    DECIMAL(10,2);
    v_existing_paid   DECIMAL(10,2);
BEGIN
    SELECT discount_source
      INTO v_discount_source
      FROM invoice
     WHERE invoice_id = NEW.invoice_id
       FOR UPDATE;

    -- BR13: Bank discounts are valid ONLY when paid by Credit Card
    IF v_discount_source = 'Bank' AND NEW.payment_method <> 'Credit Card' THEN
        RAISE EXCEPTION 'BR13 Violation: Invoice % has a Bank discount and can only be paid by Credit Card.',
            NEW.invoice_id;
    END IF;

    -- BR14: Cumulative payments cannot exceed invoice total
    SELECT total_amount
      INTO v_total_amount
      FROM v_invoice_summary
     WHERE invoice_id = NEW.invoice_id;

    SELECT COALESCE(SUM(amount), 0.00)
      INTO v_existing_paid
      FROM payment
     WHERE invoice_id = NEW.invoice_id
       AND payment_id <> COALESCE(NEW.payment_id, -1);

    IF (v_existing_paid + NEW.amount) > v_total_amount THEN
        RAISE EXCEPTION 'BR14 Violation: Payment of % exceeds remaining balance (%) on invoice %.',
            NEW.amount, (v_total_amount - v_existing_paid), NEW.invoice_id;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_validate_payment
BEFORE INSERT OR UPDATE ON payment
FOR EACH ROW
EXECUTE FUNCTION fn_validate_payment();


-- BR11, BR13, BR14: Protect issued invoices
--   * An invoice can never be moved to another reservation.
--   * Once any payment exists, tax and discount are locked. This stops the total
--     from being changed underneath existing payments (BR14), and it also covers
--     the old BR13 check (switching to a Bank discount after non-card payments):
--     no payments -> nothing to conflict with; payments -> no change allowed.
--   The function keeps its original name; the trigger now fires on any UPDATE.
CREATE OR REPLACE FUNCTION fn_validate_invoice_discount_update()
RETURNS TRIGGER AS $$
DECLARE
    v_payment_count INT;
BEGIN
    IF NEW.reservation_id IS DISTINCT FROM OLD.reservation_id THEN
        RAISE EXCEPTION 'BR11 Violation: Invoice % cannot be moved to another reservation.', OLD.invoice_id;
    END IF;

    IF NEW.tax_percent      IS DISTINCT FROM OLD.tax_percent
    OR NEW.discount_source  IS DISTINCT FROM OLD.discount_source
    OR NEW.discount_percent IS DISTINCT FROM OLD.discount_percent THEN
        SELECT COUNT(*)
          INTO v_payment_count
          FROM payment
         WHERE invoice_id = OLD.invoice_id;

        IF v_payment_count > 0 THEN
            RAISE EXCEPTION 'BR14 Violation: Tax and discount of invoice % cannot change after payments have been recorded.',
                OLD.invoice_id;
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_validate_invoice_discount_update
BEFORE UPDATE ON invoice
FOR EACH ROW
EXECUTE FUNCTION fn_validate_invoice_discount_update();


-- 7. TRIGGERS: Automatic Audit Logging & Immutability (BR16)
--    FIX: confidential columns (BR2) are no longer copied into audit_log.details,
--    because finance and audit users can read that table. For an UPDATE the log
--    only names which confidential columns changed, never their values.
--    FIX: every table except audit_log itself is now audited (BR16).
CREATE OR REPLACE FUNCTION fn_write_audit_log()
RETURNS TRIGGER AS $$
DECLARE
    v_emp_id            INT;
    v_emp_setting       TEXT;
    v_action            VARCHAR(10);
    v_record_id         VARCHAR(20);
    v_details           TEXT;
    v_sensitive         CONSTANT TEXT[] := ARRAY['password_hash', 'salary', 'cnic', 'id_number'];
    v_changed_sensitive TEXT;
BEGIN
    v_emp_setting := current_setting('app.current_employee_id', TRUE);
    IF v_emp_setting IS NOT NULL AND v_emp_setting <> '' THEN
        v_emp_id := v_emp_setting::INT;
    ELSE
        v_emp_id := NULL;
    END IF;

    IF TG_TABLE_NAME = 'guest' THEN
        v_record_id := NEW.guest_id::TEXT;
    ELSIF TG_TABLE_NAME = 'employee' THEN
        v_record_id := NEW.employee_id::TEXT;
    ELSIF TG_TABLE_NAME = 'reservation' THEN
        v_record_id := NEW.reservation_id::TEXT;
        IF v_emp_id IS NULL THEN
            v_emp_id := NEW.employee_id;
        END IF;
    ELSIF TG_TABLE_NAME = 'invoice' THEN
        v_record_id := NEW.invoice_id::TEXT;
    ELSIF TG_TABLE_NAME = 'payment' THEN
        v_record_id := NEW.payment_id::TEXT;
    ELSIF TG_TABLE_NAME = 'booking_channel' THEN
        v_record_id := NEW.channel_id::TEXT;
    ELSIF TG_TABLE_NAME = 'room' THEN
        v_record_id := NEW.room_number;
    ELSIF TG_TABLE_NAME = 'room_type' THEN
        v_record_id := NEW.room_type_id::TEXT;
    ELSIF TG_TABLE_NAME = 'reservation_room' THEN
        v_record_id := LEFT(NEW.reservation_id::TEXT || ':' || NEW.room_number, 20);
    ELSIF TG_TABLE_NAME = 'attendance' THEN
        v_record_id := NEW.attendance_id::TEXT;
    ELSIF TG_TABLE_NAME = 'staff_role' THEN
        v_record_id := NEW.role_id::TEXT;
    ELSIF TG_TABLE_NAME = 'department' THEN
        v_record_id := NEW.department_id::TEXT;
    ELSE
        v_record_id := 'UNKNOWN';
    END IF;

    IF TG_OP = 'INSERT' THEN
        v_action  := 'INSERT';
        v_details := 'Created record: ' || (to_jsonb(NEW) - v_sensitive)::TEXT;
    ELSIF TG_OP = 'UPDATE' THEN
        v_action  := 'UPDATE';
        v_details := 'Updated from ' || (to_jsonb(OLD) - v_sensitive)::TEXT
                     || ' to ' || (to_jsonb(NEW) - v_sensitive)::TEXT;

        SELECT string_agg(k, ', ' ORDER BY k)
          INTO v_changed_sensitive
          FROM unnest(v_sensitive) AS k
         WHERE to_jsonb(OLD) -> k IS DISTINCT FROM to_jsonb(NEW) -> k;

        IF v_changed_sensitive IS NOT NULL THEN
            v_details := v_details || ' [confidential columns changed, values not logged: '
                                   || v_changed_sensitive || ']';
        END IF;

        -- Nested IF ensures OLD.is_active is ONLY evaluated on guest/employee tables
        IF TG_TABLE_NAME IN ('guest', 'employee') THEN
            IF OLD.is_active = TRUE AND NEW.is_active = FALSE THEN
                v_action  := 'DEACTIVATE';
                v_details := 'Deactivated ' || TG_TABLE_NAME || ' ID ' || v_record_id;
            END IF;
        END IF;
    END IF;

    INSERT INTO audit_log (employee_id, action_type, table_name, record_id, details)
    VALUES (v_emp_id, v_action, TG_TABLE_NAME, v_record_id, v_details);

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_audit_guest
AFTER INSERT OR UPDATE ON guest
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

CREATE OR REPLACE TRIGGER trg_audit_employee
AFTER INSERT OR UPDATE ON employee
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

CREATE OR REPLACE TRIGGER trg_audit_reservation
AFTER INSERT OR UPDATE ON reservation
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

CREATE OR REPLACE TRIGGER trg_audit_invoice
AFTER INSERT OR UPDATE ON invoice
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

CREATE OR REPLACE TRIGGER trg_audit_payment
AFTER INSERT OR UPDATE ON payment
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

CREATE OR REPLACE TRIGGER trg_audit_booking_channel
AFTER INSERT OR UPDATE ON booking_channel
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

-- Added: the remaining tables (BR16: every insert/update of sensitive data)
CREATE OR REPLACE TRIGGER trg_audit_room
AFTER INSERT OR UPDATE ON room
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

CREATE OR REPLACE TRIGGER trg_audit_room_type
AFTER INSERT OR UPDATE ON room_type
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

CREATE OR REPLACE TRIGGER trg_audit_reservation_room
AFTER INSERT OR UPDATE ON reservation_room
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

CREATE OR REPLACE TRIGGER trg_audit_attendance
AFTER INSERT OR UPDATE ON attendance
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

CREATE OR REPLACE TRIGGER trg_audit_staff_role
AFTER INSERT OR UPDATE ON staff_role
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

CREATE OR REPLACE TRIGGER trg_audit_department
AFTER INSERT OR UPDATE ON department
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

-- Enforce immutability of audit_log (BR16)
CREATE OR REPLACE FUNCTION fn_protect_audit_log()
RETURNS TRIGGER AS $$
BEGIN
    RAISE EXCEPTION 'BR16 Violation: Audit log entries cannot be modified or deleted.';
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE TRIGGER trg_protect_audit_log
BEFORE UPDATE OR DELETE ON audit_log
FOR EACH ROW
EXECUTE FUNCTION fn_protect_audit_log();

CREATE OR REPLACE TRIGGER trg_protect_audit_log_truncate
BEFORE TRUNCATE ON audit_log
FOR EACH STATEMENT
EXECUTE FUNCTION fn_protect_audit_log();


-- 8. STORED PROCEDURES

-- 0. Helper: identify the acting employee for the audit trigger  [added]
--    Rejects unknown or deactivated employees (BR3). NULL means an online/system
--    action and clears any identity left over from earlier in the transaction.
CREATE OR REPLACE FUNCTION fn_set_session_employee(p_employee_id INT)
RETURNS VOID AS $$
DECLARE
    v_active BOOLEAN;
BEGIN
    IF p_employee_id IS NULL THEN
        PERFORM set_config('app.current_employee_id', '', TRUE);
        RETURN;
    END IF;

    SELECT is_active INTO v_active FROM employee WHERE employee_id = p_employee_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Employee % does not exist.', p_employee_id;
    END IF;
    IF NOT v_active THEN
        RAISE EXCEPTION 'BR3 Violation: Employee % is deactivated and cannot perform actions.', p_employee_id;
    END IF;

    PERFORM set_config('app.current_employee_id', p_employee_id::TEXT, TRUE);
END;
$$ LANGUAGE plpgsql;


-- A. Create Multi-Room Reservation (snapshots current room_type.base_rate — BR4, BR6)
CREATE OR REPLACE PROCEDURE sp_create_reservation(
    IN  p_guest_id       INT,
    IN  p_channel_id     INT,
    IN  p_employee_id    INT,
    IN  p_check_in       DATE,
    IN  p_check_out      DATE,
    IN  p_guest_count    INT,
    IN  p_room_numbers   VARCHAR(10)[],
    OUT p_reservation_id INT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_room        VARCHAR(10);
    v_rooms       VARCHAR(10)[];
    v_base_rate   DECIMAL(10,2);
    v_room_status VARCHAR(15);
BEGIN
    IF p_room_numbers IS NULL OR array_length(p_room_numbers, 1) IS NULL THEN
        RAISE EXCEPTION 'BR6 Violation: At least one room number must be provided.';
    END IF;

    IF p_check_in < CURRENT_DATE THEN
        RAISE EXCEPTION 'BR5 Violation: A reservation cannot start in the past (check-in %).', p_check_in;
    END IF;

    PERFORM fn_set_session_employee(p_employee_id);

    SELECT array_agg(DISTINCT r ORDER BY r)
      INTO v_rooms
      FROM unnest(p_room_numbers) AS r;

    INSERT INTO reservation (
        guest_id, channel_id, employee_id, check_in_date, check_out_date, guest_count, status
    )
    VALUES (
        p_guest_id, p_channel_id, p_employee_id, p_check_in, p_check_out, p_guest_count, 'Confirmed'
    )
    RETURNING reservation_id INTO p_reservation_id;

    FOREACH v_room IN ARRAY v_rooms LOOP
        SELECT rt.base_rate, rm.status
          INTO v_base_rate, v_room_status
          FROM room rm
          JOIN room_type rt ON rt.room_type_id = rm.room_type_id
         WHERE rm.room_number = v_room;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Room % does not exist.', v_room;
        END IF;

        IF v_room_status = 'Maintenance' THEN
            RAISE EXCEPTION 'BR4 Violation: Room % is under Maintenance and cannot be reserved.', v_room;
        END IF;

        INSERT INTO reservation_room (reservation_id, room_number, rate_applied)
        VALUES (p_reservation_id, v_room, v_base_rate);
    END LOOP;
END;
$$;


-- B. Check-In Guest (records trip details & marks rooms Occupied — BR4, BR9)
CREATE OR REPLACE PROCEDURE sp_check_in(
    IN p_reservation_id INT,
    IN p_employee_id    INT,
    IN p_arriving_from  VARCHAR(100),
    IN p_destination    VARCHAR(100)
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_status       VARCHAR(15);
    v_check_in     DATE;
    v_check_out    DATE;
    v_unready_room VARCHAR(10);
    v_unready_stat VARCHAR(15);
BEGIN
    PERFORM fn_set_session_employee(p_employee_id);

    SELECT status, check_in_date, check_out_date
      INTO v_status, v_check_in, v_check_out
      FROM reservation
     WHERE reservation_id = p_reservation_id;

    IF NOT FOUND OR v_status <> 'Confirmed' THEN
        RAISE EXCEPTION 'Reservation % cannot be checked in (must exist and be Confirmed).', p_reservation_id;
    END IF;

    IF CURRENT_DATE < v_check_in OR CURRENT_DATE >= v_check_out THEN
        RAISE EXCEPTION 'Reservation % can only be checked in from % until the day before %.',
            p_reservation_id, v_check_in, v_check_out;
    END IF;

    IF NULLIF(btrim(p_arriving_from), '') IS NULL OR NULLIF(btrim(p_destination), '') IS NULL THEN
        RAISE EXCEPTION 'BR9 Violation: Arriving-from and destination must be recorded at check-in.';
    END IF;

    -- Lock the rooms (fixed order) so a concurrent check-in cannot slip past the status check
    PERFORM 1
       FROM room
      WHERE room_number IN (SELECT room_number
                              FROM reservation_room
                             WHERE reservation_id = p_reservation_id)
      ORDER BY room_number
        FOR UPDATE;

    -- Ensure all assigned rooms are 'Available' before check-in
    SELECT rm.room_number, rm.status
      INTO v_unready_room, v_unready_stat
      FROM reservation_room rr
      JOIN room rm ON rm.room_number = rr.room_number
     WHERE rr.reservation_id = p_reservation_id
       AND rm.status <> 'Available'
     LIMIT 1;

    IF v_unready_room IS NOT NULL THEN
        RAISE EXCEPTION 'BR4 Violation: Room % is currently "%" and not Available for check-in.',
            v_unready_room, v_unready_stat;
    END IF;

    UPDATE reservation
       SET status        = 'Checked-In',
           arriving_from = p_arriving_from,
           destination   = p_destination
     WHERE reservation_id = p_reservation_id
       AND status = 'Confirmed';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Reservation % cannot be checked in (must exist and be Confirmed).', p_reservation_id;
    END IF;

    UPDATE room
       SET status = 'Occupied'
     WHERE room_number IN (
         SELECT room_number
           FROM reservation_room
          WHERE reservation_id = p_reservation_id
     );
END;
$$;


-- C. Check-Out Guest & Generate Invoice (BR9, BR11, BR13)
CREATE OR REPLACE PROCEDURE sp_check_out_and_invoice(
    IN  p_reservation_id   INT,
    IN  p_employee_id      INT,
    IN  p_tax_percent      DECIMAL(5,2),
    OUT p_invoice_id       INT,
    IN  p_discount_source  VARCHAR(15) DEFAULT NULL,
    IN  p_discount_percent DECIMAL(5,2) DEFAULT 0
)
LANGUAGE plpgsql
AS $$
BEGIN
    PERFORM fn_set_session_employee(p_employee_id);

    UPDATE reservation
       SET status = 'Checked-Out'
     WHERE reservation_id = p_reservation_id
       AND status = 'Checked-In';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Reservation % cannot be checked out (must be Checked-In).', p_reservation_id;
    END IF;

    -- Transition rooms to Cleaning
    UPDATE room
       SET status = 'Cleaning'
     WHERE room_number IN (
         SELECT room_number
           FROM reservation_room
          WHERE reservation_id = p_reservation_id
     );

    INSERT INTO invoice (
        reservation_id, issue_date, tax_percent, discount_source, discount_percent
    )
    VALUES (
        p_reservation_id, CURRENT_DATE, p_tax_percent, p_discount_source, COALESCE(p_discount_percent, 0)
    )
    RETURNING invoice_id INTO p_invoice_id;
END;
$$;


-- D. Toggle Online Booking Channel Status (BR8)
CREATE OR REPLACE PROCEDURE sp_toggle_online_channel(
    IN p_channel_id  INT,
    IN p_is_open     BOOLEAN,
    IN p_employee_id INT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_role VARCHAR(30);
BEGIN
    PERFORM fn_set_session_employee(p_employee_id);

    IF p_employee_id IS NOT NULL THEN
        SELECT sr.role_name
          INTO v_role
          FROM employee e
          JOIN staff_role sr ON sr.role_id = e.role_id
         WHERE e.employee_id = p_employee_id;

        IF v_role <> 'Manager' THEN
            RAISE EXCEPTION 'BR8 Violation: Only a Manager can close or reopen online booking channels.';
        END IF;
    END IF;

    UPDATE booking_channel
       SET is_open = p_is_open
     WHERE channel_id = p_channel_id
       AND is_online = TRUE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'BR8 Violation: Channel % does not exist or is not an online channel.', p_channel_id;
    END IF;
END;
$$;


-- E. Close Online Channels When No Room Is Free (BR8)
--    BR8 says the online channels are closed when no room is available for the
--    requested dates. Call this after a booking, or from a scheduled job, with
--    p_employee_id = NULL (system action). A Manager reopens with procedure D.
CREATE OR REPLACE PROCEDURE sp_close_online_channels_if_full(
    IN p_check_in    DATE,
    IN p_check_out   DATE,
    IN p_employee_id INT DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_free_rooms INT;
BEGIN
    IF p_check_in IS NULL OR p_check_out IS NULL OR p_check_out <= p_check_in THEN
        RAISE EXCEPTION 'Check-out date must be after check-in date.';
    END IF;

    PERFORM fn_set_session_employee(p_employee_id);

    SELECT COUNT(*)
      INTO v_free_rooms
      FROM room rm
     WHERE rm.status <> 'Maintenance'
       AND NOT EXISTS (
            SELECT 1
              FROM reservation_room rr
              JOIN reservation r ON r.reservation_id = rr.reservation_id
             WHERE rr.room_number = rm.room_number
               AND r.status IN ('Confirmed', 'Checked-In')
               AND p_check_in  < r.check_out_date
               AND p_check_out > r.check_in_date
       );

    IF v_free_rooms = 0 THEN
        UPDATE booking_channel
           SET is_open = FALSE
         WHERE is_online = TRUE
           AND is_open   = TRUE;

        RAISE NOTICE 'No rooms free between % and %: online booking channels closed.', p_check_in, p_check_out;
    END IF;
END;
$$;


-- F. Cancel Reservation (BR9)
--    p_employee_id may be NULL for a cancellation made online by the guest.
CREATE OR REPLACE PROCEDURE sp_cancel_reservation(
    IN p_reservation_id INT,
    IN p_employee_id    INT DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
BEGIN
    PERFORM fn_set_session_employee(p_employee_id);

    UPDATE reservation
       SET status       = 'Cancelled',
           cancelled_at = CURRENT_TIMESTAMP
     WHERE reservation_id = p_reservation_id
       AND status = 'Confirmed';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Reservation % cannot be cancelled (must exist and be Confirmed).', p_reservation_id;
    END IF;
END;
$$;


-- G. Mark No-Show (BR9)
--    Only possible once the check-in date has arrived.
CREATE OR REPLACE PROCEDURE sp_mark_no_show(
    IN p_reservation_id INT,
    IN p_employee_id    INT
)
LANGUAGE plpgsql
AS $$
BEGIN
    PERFORM fn_set_session_employee(p_employee_id);

    UPDATE reservation
       SET status = 'No-Show'
     WHERE reservation_id = p_reservation_id
       AND status = 'Confirmed'
       AND check_in_date <= CURRENT_DATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Reservation % cannot be marked No-Show (must be Confirmed and its check-in date must have arrived).',
            p_reservation_id;
    END IF;
END;
$$;


-- H. Change Room Status (BR4)
--    Housekeeping/maintenance changes (e.g. Cleaning -> Available). 'Occupied' is
--    only ever set by check-in, and an Occupied room is only released by check-out.
CREATE OR REPLACE PROCEDURE sp_set_room_status(
    IN p_room_number VARCHAR(10),
    IN p_status      VARCHAR(15),
    IN p_employee_id INT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_current VARCHAR(15);
BEGIN
    PERFORM fn_set_session_employee(p_employee_id);

    IF p_status IS NULL OR p_status NOT IN ('Available', 'Cleaning', 'Maintenance') THEN
        RAISE EXCEPTION 'BR4 Violation: Status must be Available, Cleaning or Maintenance ("Occupied" is set only by check-in).';
    END IF;

    SELECT status INTO v_current FROM room WHERE room_number = p_room_number FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Room % does not exist.', p_room_number;
    END IF;

    IF v_current = 'Occupied' THEN
        RAISE EXCEPTION 'BR4 Violation: Room % is occupied; check the guest out first.', p_room_number;
    END IF;

    UPDATE room SET status = p_status WHERE room_number = p_room_number;
END;
$$;
