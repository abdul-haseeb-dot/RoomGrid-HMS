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
)
SELECT
    i.invoice_id,
    i.reservation_id,
    i.issue_date,
    rt.nights,
    ROUND(rt.subtotal, 2) AS subtotal,
    i.discount_source,
    i.discount_percent,
    ROUND(rt.subtotal * (i.discount_percent / 100.0), 2) AS discount_amount,
    ROUND(rt.subtotal * (1 - i.discount_percent / 100.0), 2) AS taxable_amount,
    i.tax_percent,
    ROUND((rt.subtotal * (1 - i.discount_percent / 100.0)) * (i.tax_percent / 100.0), 2) AS tax_amount,
    ROUND((rt.subtotal * (1 - i.discount_percent / 100.0)) * (1 + i.tax_percent / 100.0), 2) AS total_amount,
    ROUND(COALESCE(pt.amount_paid, 0.00), 2) AS amount_paid,
    ROUND(
        ((rt.subtotal * (1 - i.discount_percent / 100.0)) * (1 + i.tax_percent / 100.0))
        - COALESCE(pt.amount_paid, 0.00),
        2
    ) AS balance_due,
    CASE
        WHEN COALESCE(pt.amount_paid, 0.00) = 0 THEN 'Unpaid'
        WHEN COALESCE(pt.amount_paid, 0.00) <
             ROUND((rt.subtotal * (1 - i.discount_percent / 100.0)) * (1 + i.tax_percent / 100.0), 2)
             THEN 'Partial'
        ELSE 'Paid'
    END AS payment_status
FROM invoice i
JOIN room_totals rt ON rt.reservation_id = i.reservation_id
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

CREATE TRIGGER trg_prevent_delete_guest
BEFORE DELETE ON guest
FOR EACH ROW
EXECUTE FUNCTION fn_prevent_physical_delete();

CREATE TRIGGER trg_prevent_delete_employee
BEFORE DELETE ON employee
FOR EACH ROW
EXECUTE FUNCTION fn_prevent_physical_delete();


-- 3. TRIGGER: Channel Open & Processing Employee Rules (BR8, BR10)
CREATE OR REPLACE FUNCTION fn_validate_reservation_channel()
RETURNS TRIGGER AS $$
DECLARE
    v_is_online BOOLEAN;
    v_is_open   BOOLEAN;
    v_ch_name   VARCHAR(30);
BEGIN
    SELECT is_online, is_open, channel_name
      INTO v_is_online, v_is_open, v_ch_name
      FROM booking_channel
     WHERE channel_id = NEW.channel_id;

    -- BR8: Reject new bookings if the online channel is closed
    IF TG_OP = 'INSERT' AND NOT v_is_open THEN
        RAISE EXCEPTION 'BR8 Violation: Booking channel "%" is currently closed due to high occupancy.', v_ch_name;
    END IF;

    -- BR10: Online channels must have NULL employee_id; Walk-in/Phone require an employee_id
    IF v_is_online AND NEW.employee_id IS NOT NULL THEN
        RAISE EXCEPTION 'BR10 Violation: Online booking channel "%" cannot have a processing employee.', v_ch_name;
    ELSIF NOT v_is_online AND NEW.employee_id IS NULL THEN
        RAISE EXCEPTION 'BR10 Violation: Channel "%" requires a processing employee_id.', v_ch_name;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_reservation_channel
BEFORE INSERT OR UPDATE OF channel_id, employee_id ON reservation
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

CREATE TRIGGER trg_prevent_double_booking_resroom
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

CREATE TRIGGER trg_prevent_double_booking_reservation
BEFORE UPDATE OF check_in_date, check_out_date, status ON reservation
FOR EACH ROW
EXECUTE FUNCTION fn_prevent_double_booking_on_res_update();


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
    v_res_id := COALESCE(NEW.reservation_id, OLD.reservation_id);

    SELECT guest_count
      INTO v_guest_count
      FROM reservation
     WHERE reservation_id = v_res_id;

    IF NOT FOUND THEN
        RETURN NULL;
    END IF;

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

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE CONSTRAINT TRIGGER trg_check_capacity_reservation
AFTER INSERT OR UPDATE OF guest_count ON reservation
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION fn_check_reservation_capacity();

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

CREATE TRIGGER trg_validate_invoice_creation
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
     WHERE invoice_id = NEW.invoice_id;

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

CREATE TRIGGER trg_validate_payment
BEFORE INSERT OR UPDATE ON payment
FOR EACH ROW
EXECUTE FUNCTION fn_validate_payment();


-- BR13: Prevent switching an invoice to Bank discount if non-Credit Card payments exist
CREATE OR REPLACE FUNCTION fn_validate_invoice_discount_update()
RETURNS TRIGGER AS $$
DECLARE
    v_non_card_count INT;
BEGIN
    IF NEW.discount_source = 'Bank' THEN
        SELECT COUNT(*)
          INTO v_non_card_count
          FROM payment
         WHERE invoice_id = NEW.invoice_id
           AND payment_method <> 'Credit Card';

        IF v_non_card_count > 0 THEN
            RAISE EXCEPTION 'BR13 Violation: Cannot apply Bank discount to invoice % because non-Credit Card payments already exist.',
                NEW.invoice_id;
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_validate_invoice_discount_update
BEFORE UPDATE OF discount_source ON invoice
FOR EACH ROW
EXECUTE FUNCTION fn_validate_invoice_discount_update();


-- 7. TRIGGERS: Automatic Audit Logging & Immutability (BR16)
CREATE OR REPLACE FUNCTION fn_write_audit_log()
RETURNS TRIGGER AS $$
DECLARE
    v_emp_id      INT;
    v_emp_setting TEXT;
    v_action      VARCHAR(10);
    v_record_id   VARCHAR(20);
    v_details     TEXT;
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
    ELSE
        v_record_id := 'UNKNOWN';
    END IF;

    IF TG_OP = 'INSERT' THEN
        v_action  := 'INSERT';
        v_details := 'Created record: ' || row_to_json(NEW)::TEXT;
    ELSIF TG_OP = 'UPDATE' THEN
        v_action  := 'UPDATE';
        v_details := 'Updated from ' || row_to_json(OLD)::TEXT || ' to ' || row_to_json(NEW)::TEXT;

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

CREATE TRIGGER trg_audit_guest
AFTER INSERT OR UPDATE ON guest
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

CREATE TRIGGER trg_audit_employee
AFTER INSERT OR UPDATE ON employee
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

CREATE TRIGGER trg_audit_reservation
AFTER INSERT OR UPDATE ON reservation
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

CREATE TRIGGER trg_audit_invoice
AFTER INSERT OR UPDATE ON invoice
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

CREATE TRIGGER trg_audit_payment
AFTER INSERT OR UPDATE ON payment
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

CREATE TRIGGER trg_audit_booking_channel
AFTER UPDATE ON booking_channel
FOR EACH ROW EXECUTE FUNCTION fn_write_audit_log();

-- Enforce immutability of audit_log (BR16)
CREATE OR REPLACE FUNCTION fn_protect_audit_log()
RETURNS TRIGGER AS $$
BEGIN
    RAISE EXCEPTION 'BR16 Violation: Audit log entries cannot be modified or deleted.';
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_protect_audit_log
BEFORE UPDATE OR DELETE ON audit_log
FOR EACH ROW
EXECUTE FUNCTION fn_protect_audit_log();


-- 8. STORED PROCEDURES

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
    v_base_rate   DECIMAL(10,2);
    v_room_status VARCHAR(15);
BEGIN
    IF p_room_numbers IS NULL OR array_length(p_room_numbers, 1) IS NULL THEN
        RAISE EXCEPTION 'BR6 Violation: At least one room number must be provided.';
    END IF;

    IF p_employee_id IS NOT NULL THEN
        PERFORM set_config('app.current_employee_id', p_employee_id::TEXT, TRUE);
    END IF;

    INSERT INTO reservation (
        guest_id, channel_id, employee_id, check_in_date, check_out_date, guest_count, status
    )
    VALUES (
        p_guest_id, p_channel_id, p_employee_id, p_check_in, p_check_out, p_guest_count, 'Confirmed'
    )
    RETURNING reservation_id INTO p_reservation_id;

    FOREACH v_room IN ARRAY p_room_numbers LOOP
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
    v_unready_room VARCHAR(10);
    v_unready_stat VARCHAR(15);
BEGIN
    IF p_employee_id IS NOT NULL THEN
        PERFORM set_config('app.current_employee_id', p_employee_id::TEXT, TRUE);
    END IF;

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
    IF p_employee_id IS NOT NULL THEN
        PERFORM set_config('app.current_employee_id', p_employee_id::TEXT, TRUE);
    END IF;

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
BEGIN
    IF p_employee_id IS NOT NULL THEN
        PERFORM set_config('app.current_employee_id', p_employee_id::TEXT, TRUE);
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