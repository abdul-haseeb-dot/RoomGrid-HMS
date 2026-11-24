CREATE TABLE staff_role (
    role_id      SERIAL       PRIMARY KEY,
    role_name    VARCHAR(30)  NOT NULL UNIQUE,
    description  VARCHAR(150)
);

CREATE TABLE department (
    department_id    SERIAL       PRIMARY KEY,
    department_name  VARCHAR(50)  NOT NULL UNIQUE
);

CREATE TABLE room_type (
    room_type_id  SERIAL         PRIMARY KEY,
    type_name     VARCHAR(50)    NOT NULL UNIQUE,
    capacity      INT            NOT NULL CHECK (capacity > 0),
    base_rate     DECIMAL(10,2)  NOT NULL CHECK (base_rate >= 0),
    bed_type      VARCHAR(30)    NOT NULL,
    description   VARCHAR(200)
);

CREATE TABLE booking_channel (
    channel_id    SERIAL       PRIMARY KEY,
    channel_name  VARCHAR(30)  NOT NULL UNIQUE
                  CHECK (channel_name IN ('Walk-in','Phone','Website','Channel Manager')),
    is_online     BOOLEAN      NOT NULL,
    is_open       BOOLEAN      NOT NULL DEFAULT TRUE,
    -- only online channels can be closed (BR8)
    CONSTRAINT chk_channel_open CHECK (is_online OR is_open)
);

CREATE TABLE employee (
    employee_id    SERIAL         PRIMARY KEY,
    role_id        INT            NOT NULL,
    department_id  INT            NOT NULL,
    full_name      VARCHAR(100)   NOT NULL,
    cnic           VARCHAR(15)    NOT NULL UNIQUE,
    phone          VARCHAR(20)    NOT NULL,
    salary         DECIMAL(10,2)  NOT NULL CHECK (salary >= 0),
    hire_date      DATE           NOT NULL,
    username       VARCHAR(50)    NOT NULL UNIQUE,
    password_hash  VARCHAR(255)   NOT NULL,
    is_active      BOOLEAN        NOT NULL DEFAULT TRUE,
    CONSTRAINT fk_employee_role
        FOREIGN KEY (role_id) REFERENCES staff_role(role_id)
        ON DELETE RESTRICT,
    CONSTRAINT fk_employee_department
        FOREIGN KEY (department_id) REFERENCES department(department_id)
        ON DELETE RESTRICT
);

CREATE TABLE guest (
    guest_id        SERIAL        PRIMARY KEY,
    full_name       VARCHAR(100)  NOT NULL,
    id_type         VARCHAR(10)   NOT NULL CHECK (id_type IN ('CNIC','Passport')),
    id_number       VARCHAR(30)   NOT NULL,
    phone           VARCHAR(20)   NOT NULL,
    email           VARCHAR(100),
    home_address    VARCHAR(200),
    loyalty_status  VARCHAR(10)   NOT NULL DEFAULT 'None'
                    CHECK (loyalty_status IN ('None','Silver','Gold','Platinum')),
    is_active       BOOLEAN       NOT NULL DEFAULT TRUE,
    -- BR1: one guest per ID type + number
    CONSTRAINT uq_guest_identity UNIQUE (id_type, id_number)
);

CREATE TABLE room (
    room_number   VARCHAR(10)  PRIMARY KEY,
    room_type_id  INT          NOT NULL,
    floor_no      INT          NOT NULL CHECK (floor_no >= 0),
    status        VARCHAR(15)  NOT NULL DEFAULT 'Available'
                  CHECK (status IN ('Available','Occupied','Cleaning','Maintenance')),
    CONSTRAINT fk_room_type
        FOREIGN KEY (room_type_id) REFERENCES room_type(room_type_id)
        ON DELETE RESTRICT
);

CREATE TABLE attendance (
    attendance_id  SERIAL       PRIMARY KEY,
    employee_id    INT          NOT NULL,
    work_date      DATE         NOT NULL,
    shift_type     VARCHAR(10)  NOT NULL CHECK (shift_type IN ('Morning','Evening','Night')),
    clock_in       TIMESTAMP,
    clock_out      TIMESTAMP,
    status         VARCHAR(10)  NOT NULL CHECK (status IN ('Present','Late','Absent')),
    CONSTRAINT fk_attendance_employee
        FOREIGN KEY (employee_id) REFERENCES employee(employee_id)
        ON DELETE RESTRICT,
    -- BR17: one record per employee per work date
    CONSTRAINT uq_attendance_day UNIQUE (employee_id, work_date),
    CONSTRAINT chk_clock_order CHECK (clock_out > clock_in)
);

CREATE TABLE reservation (
    reservation_id  SERIAL        PRIMARY KEY,
    guest_id        INT           NOT NULL,
    channel_id      INT           NOT NULL,
    employee_id     INT,          -- NULL for website / channel-manager bookings (BR10)
    check_in_date   DATE          NOT NULL,
    check_out_date  DATE          NOT NULL,
    guest_count     INT           NOT NULL CHECK (guest_count > 0),
    arriving_from   VARCHAR(100),
    destination     VARCHAR(100),
    status          VARCHAR(15)   NOT NULL DEFAULT 'Confirmed'
                    CHECK (status IN ('Confirmed','Checked-In','Checked-Out','Cancelled','No-Show')),
    created_at      TIMESTAMP     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    cancelled_at    TIMESTAMP,
    CONSTRAINT fk_reservation_guest
        FOREIGN KEY (guest_id) REFERENCES guest(guest_id)
        ON DELETE RESTRICT,
    CONSTRAINT fk_reservation_channel
        FOREIGN KEY (channel_id) REFERENCES booking_channel(channel_id)
        ON DELETE RESTRICT,
    CONSTRAINT fk_reservation_employee
        FOREIGN KEY (employee_id) REFERENCES employee(employee_id)
        ON DELETE RESTRICT,
    CONSTRAINT chk_stay_dates CHECK (check_out_date > check_in_date),
    -- cancelled_at is set exactly when status = 'Cancelled' (BR9)
    CONSTRAINT chk_cancelled_at
        CHECK ((status = 'Cancelled') = (cancelled_at IS NOT NULL)),
    -- trip details required once the guest has checked in (BR9)
    CONSTRAINT chk_trip_details
        CHECK (status NOT IN ('Checked-In','Checked-Out')
               OR (arriving_from IS NOT NULL AND destination IS NOT NULL))
);

CREATE TABLE reservation_room (
    reservation_id  INT            NOT NULL,
    room_number     VARCHAR(10)    NOT NULL,
    rate_applied    DECIMAL(10,2)  NOT NULL CHECK (rate_applied >= 0),
    PRIMARY KEY (reservation_id, room_number),
    CONSTRAINT fk_resroom_reservation
        FOREIGN KEY (reservation_id) REFERENCES reservation(reservation_id)
        ON DELETE RESTRICT,
    CONSTRAINT fk_resroom_room
        FOREIGN KEY (room_number) REFERENCES room(room_number)
        ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE invoice (
    invoice_id        SERIAL        PRIMARY KEY,
    reservation_id    INT           NOT NULL UNIQUE,  -- enforces the 1:1 link (BR11)
    issue_date        DATE          NOT NULL,
    tax_percent       DECIMAL(5,2)  NOT NULL CHECK (tax_percent BETWEEN 0 AND 100),
    discount_source   VARCHAR(15)
                      CHECK (discount_source IN ('Marketing','Government','Bank','Loyalty')),
    discount_percent  DECIMAL(5,2)  NOT NULL DEFAULT 0
                      CHECK (discount_percent BETWEEN 0 AND 100),
    CONSTRAINT fk_invoice_reservation
        FOREIGN KEY (reservation_id) REFERENCES reservation(reservation_id)
        ON DELETE RESTRICT,
    -- no discount percentage without a source (BR13)
    CONSTRAINT chk_discount_source
        CHECK (discount_source IS NOT NULL OR discount_percent = 0)
);

CREATE TABLE payment (
    payment_id      SERIAL         PRIMARY KEY,
    invoice_id      INT            NOT NULL,
    amount          DECIMAL(10,2)  NOT NULL CHECK (amount > 0),
    payment_method  VARCHAR(20)    NOT NULL
                    CHECK (payment_method IN ('Cash','Credit Card','Bank Transfer')),
    payment_date    TIMESTAMP      NOT NULL DEFAULT CURRENT_TIMESTAMP,
    reference_no    VARCHAR(50),
    CONSTRAINT fk_payment_invoice
        FOREIGN KEY (invoice_id) REFERENCES invoice(invoice_id)
        ON DELETE RESTRICT
);

CREATE TABLE audit_log (
    log_id       SERIAL       PRIMARY KEY,
    employee_id  INT,         -- NULL for online / system actions (BR16)
    action_type  VARCHAR(10)  NOT NULL
                 CHECK (action_type IN ('INSERT','UPDATE','DEACTIVATE')),
    table_name   VARCHAR(50)  NOT NULL,
    record_id    VARCHAR(20)  NOT NULL,
    action_time  TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    details      TEXT,
    CONSTRAINT fk_audit_employee
        FOREIGN KEY (employee_id) REFERENCES employee(employee_id)
        ON DELETE RESTRICT
);

-- ---------------------------------------------------------------------
-- Indexes on Foreign Keys
-- ---------------------------------------------------------------------

CREATE INDEX idx_employee_role        ON employee(role_id);
CREATE INDEX idx_employee_department  ON employee(department_id);
CREATE INDEX idx_room_type            ON room(room_type_id);
CREATE INDEX idx_reservation_guest    ON reservation(guest_id);
CREATE INDEX idx_reservation_channel  ON reservation(channel_id);
CREATE INDEX idx_reservation_employee ON reservation(employee_id);
CREATE INDEX idx_reservation_dates    ON reservation(check_in_date, check_out_date);
CREATE INDEX idx_resroom_room         ON reservation_room(room_number);
CREATE INDEX idx_payment_invoice      ON payment(invoice_id);
CREATE INDEX idx_audit_employee       ON audit_log(employee_id);
CREATE INDEX idx_audit_time           ON audit_log(action_time);
