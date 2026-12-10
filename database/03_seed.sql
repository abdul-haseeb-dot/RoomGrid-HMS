-- =====================================================================
-- Hotel Management System: sample data
-- Run AFTER 01_schema.sql and 02_triggers_and_procedures.sql, on EMPTY tables
-- (run 04_clear_data.sql first if the database already holds data).
--
-- The whole script is one transaction: it either loads completely or not at all.
-- All data goes through the real triggers, so the audit log fills up exactly as
-- it would in production and every business rule is checked while loading.
--
-- Dates are relative to the day you run it (past stays, guests in-house today,
-- and future bookings), so the reports always look current. Randomness is seeded,
-- so two runs on the same day produce the same data.
--
-- Rough size: 25 employees, 70 rooms, 189 guests, ~2,400 reservations with their
-- invoices and payments, ~1,000 attendance rows, and ~10,000 audit rows created
-- by the triggers along the way.
-- Password hashes are placeholders that only look like bcrypt: they are not real
-- hashes of any password (real hashing belongs in the application).
-- Tax rates are illustrative, not official figures.
-- =====================================================================

BEGIN;

-- Safety guard: refuse to run on top of existing data
DO $guard$
BEGIN
    IF EXISTS (SELECT 1 FROM staff_role)
    OR EXISTS (SELECT 1 FROM employee)
    OR EXISTS (SELECT 1 FROM guest)
    OR EXISTS (SELECT 1 FROM room) THEN
        RAISE EXCEPTION 'Seed aborted: tables already contain data. Run 04_clear_data.sql first.';
    END IF;
END
$guard$;


-- ---------------------------------------------------------------------
-- 1. Reference data: roles, departments, room types, booking channels
-- ---------------------------------------------------------------------

INSERT INTO staff_role (role_name, description) VALUES
    ('Front Desk',      'Registers guests, handles reservations, check-in/check-out, invoices and payments'),
    ('Manager',         'Manages rooms, rates and booking channels; views occupancy and revenue reports'),
    ('Finance Officer', 'Read-only access to invoices, payments and the audit log'),
    ('Auditor',         'Read-only review of the audit log, user roles and financial records'),
    ('HR Officer',      'Maintains employee and department records and daily attendance'),
    ('IT Admin',        'Creates and deactivates accounts, assigns roles, monitors audit logs and integrations');

INSERT INTO department (department_name) VALUES
    ('Management'),
    ('Front Office'),
    ('Finance'),
    ('Audit'),
    ('Human Resources'),
    ('Information Technology');

INSERT INTO room_type (type_name, capacity, base_rate, bed_type, description) VALUES
    ('Deluxe Room',        2,  28000.00, 'Queen',            'City-view room with work desk, minibar and rain shower'),
    ('Twin Room',          2,  30000.00, '2 Twin Beds',      'Two single beds, ideal for colleagues travelling together'),
    ('Executive Room',     2,  38000.00, 'King',             'Higher floor king room with lounge access and complimentary breakfast'),
    ('Family Room',        4,  48000.00, '2 Queen Beds',     'Spacious room with two queen beds and a seating area'),
    ('Junior Suite',       3,  65000.00, 'King + Sofa Bed',  'Suite with separate sitting area and sofa bed'),
    ('Executive Suite',    4,  95000.00, 'King',             'Large suite with living room, dining table and butler service'),
    ('Presidential Suite', 6, 250000.00, '2 King Beds',      'Top-floor suite with two bedrooms, private dining room and city skyline view');

INSERT INTO booking_channel (channel_name, is_online, is_open) VALUES
    ('Walk-in',         FALSE, TRUE),
    ('Phone',           FALSE, TRUE),
    ('Website',         TRUE,  TRUE),
    ('Channel Manager', TRUE,  TRUE);


-- ---------------------------------------------------------------------
-- 2. Employees (25: 2 front-desk staff are marked as having left at the end)
-- ---------------------------------------------------------------------

INSERT INTO employee (role_id, department_id, full_name, cnic, phone, salary, hire_date, username, password_hash)
SELECT sr.role_id,
       d.department_id,
       v.full_name,
       (ARRAY['42101','42201','42301','35202','61101'])[1 + v.n % 5]
           || '-' || lpad(((v.n * 7654321 + 1234567) % 10000000)::text, 7, '0')
           || '-' || (1 + v.n % 2)::text,
       '03' || lpad((10 + (v.n * 7) % 40)::text, 2, '0') || '-'
            || lpad(((v.n * 3456789 + 7654321) % 10000000)::text, 7, '0'),
       v.salary,
       v.hire_date,
       v.username,
       '$2b$12$' || substr(md5(v.username) || md5(v.username || 'x') || md5(v.username || 'y'), 1, 53)
FROM (VALUES
    ( 1, 'Ahmed Raza',        'Front Desk',      'Front Office',           72000.00, DATE '2021-03-15', 'ahmed.raza'),
    ( 2, 'Sana Malik',        'Front Desk',      'Front Office',           68000.00, DATE '2022-01-10', 'sana.malik'),
    ( 3, 'Bilal Hussain',     'Front Desk',      'Front Office',           65000.00, DATE '2022-07-04', 'bilal.hussain'),
    ( 4, 'Hira Fatima',       'Front Desk',      'Front Office',           70000.00, DATE '2021-09-20', 'hira.fatima'),
    ( 5, 'Usman Tariq',       'Front Desk',      'Front Office',           62000.00, DATE '2023-02-13', 'usman.tariq'),
    ( 6, 'Zainab Qureshi',    'Front Desk',      'Front Office',           66000.00, DATE '2023-05-22', 'zainab.qureshi'),
    ( 7, 'Faisal Mehmood',    'Front Desk',      'Front Office',           60000.00, DATE '2024-01-08', 'faisal.mehmood'),
    ( 8, 'Ayesha Siddiqui',   'Front Desk',      'Front Office',           64000.00, DATE '2024-06-17', 'ayesha.siddiqui'),
    ( 9, 'Kamran Akbar',      'Front Desk',      'Front Office',           63000.00, DATE '2019-11-11', 'kamran.akbar'),
    (10, 'Mehwish Rafiq',     'Front Desk',      'Front Office',           61000.00, DATE '2020-08-03', 'mehwish.rafiq'),
    (11, 'Imran Sheikh',      'Manager',         'Management',            380000.00, DATE '2018-04-02', 'imran.sheikh'),
    (12, 'Nadia Anwar',       'Manager',         'Front Office',          240000.00, DATE '2019-06-24', 'nadia.anwar'),
    (13, 'Tariq Mahmood',     'Manager',         'Management',            265000.00, DATE '2020-02-17', 'tariq.mahmood'),
    (14, 'Rabia Khan',        'Finance Officer', 'Finance',               165000.00, DATE '2020-10-05', 'rabia.khan'),
    (15, 'Saad Ahmed',        'Finance Officer', 'Finance',               142000.00, DATE '2022-03-28', 'saad.ahmed'),
    (16, 'Maryam Javed',      'Finance Officer', 'Finance',               128000.00, DATE '2023-08-14', 'maryam.javed'),
    (17, 'Hamza Ali',         'Finance Officer', 'Finance',               120000.00, DATE '2024-04-01', 'hamza.ali'),
    (18, 'Farhan Zaidi',      'Auditor',         'Audit',                 195000.00, DATE '2019-09-09', 'farhan.zaidi'),
    (19, 'Sadia Noor',        'Auditor',         'Audit',                 172000.00, DATE '2021-12-06', 'sadia.noor'),
    (20, 'Amna Shahid',       'HR Officer',      'Human Resources',       148000.00, DATE '2020-05-18', 'amna.shahid'),
    (21, 'Danish Iqbal',      'HR Officer',      'Human Resources',       126000.00, DATE '2022-09-12', 'danish.iqbal'),
    (22, 'Komal Rehman',      'HR Officer',      'Human Resources',       115000.00, DATE '2024-02-26', 'komal.rehman'),
    (23, 'Adeel Haider',      'IT Admin',        'Information Technology',245000.00, DATE '2019-03-04', 'adeel.haider'),
    (24, 'Rizwan Baig',       'IT Admin',        'Information Technology',198000.00, DATE '2021-07-19', 'rizwan.baig'),
    (25, 'Fiza Anjum',        'IT Admin',        'Information Technology',172000.00, DATE '2023-10-02', 'fiza.anjum')
) AS v(n, full_name, role_name, department_name, salary, hire_date, username)
JOIN staff_role sr ON sr.role_name = v.role_name
JOIN department d  ON d.department_name = v.department_name;


-- ---------------------------------------------------------------------
-- 3. Rooms: 70 rooms on 7 floors (10 per floor), room number = floor*100 + n
-- ---------------------------------------------------------------------

INSERT INTO room (room_number, room_type_id, floor_no, status)
SELECT (f * 100 + n)::TEXT,
       rt.room_type_id,
       f,
       'Available'
FROM generate_series(1, 7) AS f
CROSS JOIN generate_series(1, 10) AS n
JOIN room_type rt ON rt.type_name = CASE
        WHEN f = 1 AND n <= 7  THEN 'Deluxe Room'
        WHEN f = 1             THEN 'Twin Room'
        WHEN f = 2 AND n <= 7  THEN 'Deluxe Room'
        WHEN f = 2             THEN 'Twin Room'
        WHEN f = 3 AND n <= 6  THEN 'Deluxe Room'
        WHEN f = 3             THEN 'Twin Room'
        WHEN f = 4 AND n <= 4  THEN 'Deluxe Room'
        WHEN f = 4             THEN 'Executive Room'
        WHEN f = 5 AND n <= 6  THEN 'Executive Room'
        WHEN f = 5             THEN 'Family Room'
        WHEN f = 6 AND n <= 4  THEN 'Family Room'
        WHEN f = 6 AND n <= 8  THEN 'Junior Suite'
        WHEN f = 6             THEN 'Executive Room'
        WHEN f = 7 AND n <= 2  THEN 'Junior Suite'
        WHEN f = 7 AND n <= 4  THEN 'Executive Room'
        WHEN f = 7 AND n <= 8  THEN 'Executive Suite'
        ELSE                        'Presidential Suite'
    END;


-- ---------------------------------------------------------------------
-- 4. Guests: 150 local (CNIC), then 10 overseas Pakistanis and 30 foreign
--    visitors (passport). Locals come first because they are the repeat
--    customers in the reservation generator below.
-- ---------------------------------------------------------------------

DO $guests$
DECLARE
    m_first    TEXT[] := ARRAY['Muhammad','Ali','Ahmed','Hassan','Hussain','Usman','Bilal','Omar','Fahad','Zain',
                               'Hamza','Saad','Imran','Kamran','Faisal','Tariq','Asad','Danish','Junaid','Shahid',
                               'Rizwan','Adnan','Arslan','Waqas','Salman','Yasir','Nabeel','Shoaib','Taimoor','Haris'];
    f_first    TEXT[] := ARRAY['Ayesha','Fatima','Zainab','Hira','Sana','Maryam','Amna','Noor','Sadia','Rabia',
                               'Mahnoor','Iqra','Bushra','Nimra','Laiba','Areeba','Sidra','Komal','Anam','Mehwish'];
    last_names TEXT[] := ARRAY['Khan','Ahmed','Malik','Sheikh','Qureshi','Siddiqui','Chaudhry','Butt','Mirza','Rizvi',
                               'Hashmi','Baig','Ansari','Farooqui','Memon','Abbasi','Javed','Raza','Iqbal','Hussain',
                               'Shah','Lodhi','Awan','Gill','Bhatti','Niazi','Zaidi','Kazmi','Paracha','Dar'];
    cnic_codes TEXT[] := ARRAY['42101','42201','42301','42401','35202','35201','37405','61101','17301','54000',
                               '33100','38302','44103','41303','45202','31202'];
    areas      TEXT[] := ARRAY['DHA Phase 6, Karachi','Clifton Block 4, Karachi','Gulshan-e-Iqbal, Karachi',
                               'North Nazimabad, Karachi','PECHS, Karachi','Bahria Town, Lahore','Gulberg III, Lahore',
                               'Model Town, Lahore','F-8 Markaz, Islamabad','G-11, Islamabad','Hayatabad, Peshawar',
                               'Satellite Town, Quetta','Cantt, Multan','Peoples Colony, Faisalabad','Latifabad, Hyderabad',
                               'Saddar, Rawalpindi'];
    domains    TEXT[] := ARRAY['gmail.com','gmail.com','yahoo.com','hotmail.com','outlook.com'];
    i          INT;
    v_male     BOOLEAN;
    v_first    TEXT;
    v_last     TEXT;
BEGIN
    PERFORM setseed(0.42);

    FOR i IN 1..150 LOOP
        v_male  := random() < 0.58;
        v_first := CASE WHEN v_male
                        THEN m_first[1 + floor(random() * array_length(m_first, 1))::INT]
                        ELSE f_first[1 + floor(random() * array_length(f_first, 1))::INT] END;
        v_last  := last_names[1 + floor(random() * array_length(last_names, 1))::INT];

        INSERT INTO guest (full_name, id_type, id_number, phone, email, home_address)
        VALUES (
            v_first || ' ' || v_last,
            'CNIC',
            cnic_codes[1 + floor(random() * array_length(cnic_codes, 1))::INT]
                || '-' || lpad(floor(random() * 10000000)::INT::TEXT, 7, '0')
                || '-' || CASE WHEN v_male THEN (1 + 2 * floor(random() * 5))::INT
                               ELSE (2 + 2 * floor(random() * 4))::INT END,
            '03' || lpad(floor(random() * 50)::INT::TEXT, 2, '0')
                 || '-' || lpad(floor(random() * 10000000)::INT::TEXT, 7, '0'),
            CASE WHEN random() < 0.85
                 THEN lower(v_first || '.' || v_last) || (10 + floor(random() * 90))::INT
                      || '@' || domains[1 + floor(random() * array_length(domains, 1))::INT]
            END,
            CASE WHEN random() < 0.92
                 THEN 'House ' || (1 + floor(random() * 400))::INT
                      || ', Street ' || (1 + floor(random() * 40))::INT
                      || ', ' || areas[1 + floor(random() * array_length(areas, 1))::INT]
            END
        )
        ON CONFLICT (id_type, id_number) DO NOTHING;
    END LOOP;
END
$guests$;

INSERT INTO guest (full_name, id_type, id_number, phone, email, home_address) VALUES
    -- Overseas Pakistanis (Pakistani passports)
    ('Asif Mahmood',       'Passport', 'AB1204518', '+44 7700 900141',  'asif.mahmood@outlook.com',   'Flat 14, 22 Green Lane, Birmingham, UK'),
    ('Saira Bano',         'Passport', 'BC3317702', '+1 416 555 0138',  'saira.bano@gmail.com',       '45 Elmwood Drive, Mississauga, Canada'),
    ('Khalid Mehmood',     'Passport', 'CD5560931', '+971 50 555 0172', 'khalid.mehmood@gmail.com',   'Villa 8, Al Nahda, Sharjah, UAE'),
    ('Nazia Parveen',      'Passport', 'DE7742096', '+966 55 555 0194', 'nazia.parveen@yahoo.com',    'Al Rawdah District, Jeddah, Saudi Arabia'),
    ('Tahir Abbas',        'Passport', 'EF2281457', '+974 5555 0123',   'tahir.abbas@gmail.com',      'Al Sadd, Doha, Qatar'),
    ('Rubina Aslam',       'Passport', 'FG9034821', '+1 718 555 0166',  'rubina.aslam@hotmail.com',   '88-12 Hillside Avenue, Queens, New York, USA'),
    ('Shoaib Anwar',       'Passport', 'GH4416673', '+44 7700 900263',  'shoaib.anwar@gmail.com',     '17 Cromwell Road, Bradford, UK'),
    ('Farzana Yasmin',     'Passport', 'HJ6678120', '+61 455 550 187',  'farzana.yasmin@gmail.com',   '12 Wattle Street, Sydney, Australia'),
    ('Naveed Iqbal',      'Passport', 'JK1190354', '+49 151 5550 132', 'naveed.iqbal@gmail.com',     'Hauptstrasse 41, Frankfurt, Germany'),
    ('Mubashir Hassan',    'Passport', 'KL8825409', '+971 55 555 0145', 'mubashir.hassan@gmail.com',  'Marina Walk, Dubai, UAE'),
    -- Foreign visitors
    ('James Carter',       'Passport', '541209837', '+1 202 555 0143',  'james.carter@gmail.com',     '1420 Maple Avenue, Chicago, USA'),
    ('Emily Johnson',      'Passport', '538870146', '+1 303 555 0119',  'emily.johnson@outlook.com',  '77 Aspen Court, Denver, USA'),
    ('Michael Thompson',   'Passport', '532087164', '+44 7700 900318',  'michael.thompson@gmail.com', '9 Albert Street, London, UK'),
    ('Sarah Williams',     'Passport', '529914480', '+44 7700 900427',  'sarah.williams@yahoo.com',   '31 Oak Lane, Manchester, UK'),
    ('Daniel Roberts',     'Passport', 'QC482916',  '+1 604 555 0182',  'daniel.roberts@gmail.com',   '210 Granville Street, Vancouver, Canada'),
    ('Olivia Brown',       'Passport', 'PA7213098', '+61 455 550 129',  'olivia.brown@gmail.com',     '58 Collins Street, Melbourne, Australia'),
    ('Ahmed Al-Mansoori',  'Passport', 'A88412076', '+971 50 555 0111', 'ahmed.mansoori@gmail.com',   'Jumeirah 2, Dubai, UAE'),
    ('Fatima Al-Harbi',    'Passport', 'P7745203',  '+966 50 555 0126', 'fatima.harbi@gmail.com',      'Olaya District, Riyadh, Saudi Arabia'),
    ('Mohammed Al-Rashid', 'Passport', 'K2209841',  '+965 5555 0178',   'm.alrashid@gmail.com',       'Salmiya, Kuwait City, Kuwait'),
    ('Yusuf Demir',        'Passport', 'U17654092', '+90 532 555 0114', 'yusuf.demir@gmail.com',      'Besiktas, Istanbul, Turkey'),
    ('Elif Kaya',          'Passport', 'U19920374', '+90 533 555 0155', 'elif.kaya@hotmail.com',      'Cankaya, Ankara, Turkey'),
    ('Chen Wei',           'Passport', 'E65410228', '+86 138 5550 0161','chen.wei@outlook.com',       'Pudong District, Shanghai, China'),
    ('Li Na',              'Passport', 'E72298143', '+86 139 5550 0172','li.na@gmail.com',            'Chaoyang District, Beijing, China'),
    ('Hiroshi Tanaka',     'Passport', 'TK4417298', '+81 90 5550 0188', 'hiroshi.tanaka@gmail.com',   'Minato-ku, Tokyo, Japan'),
    ('Anna Mueller',       'Passport', 'C01X72046', '+49 171 5550 119', 'anna.mueller@web.de',        'Leopoldstrasse 22, Munich, Germany'),
    ('Pierre Dubois',      'Passport', '19AB27564', '+33 6 55 50 01 42','pierre.dubois@gmail.com',    '14 Rue Lafayette, Paris, France'),
    ('Sophie Martin',      'Passport', '20CD83159', '+33 6 55 50 01 87','sophie.martin@outlook.com',  '6 Rue Victor Hugo, Lyon, France'),
    ('Marco Rossi',        'Passport', 'YA3319857', '+39 333 555 0129', 'marco.rossi@gmail.com',      'Via Garibaldi 18, Milan, Italy'),
    ('Elena Petrova',      'Passport', '751209346', '+7 916 555 0134',  'elena.petrova@gmail.com',    'Tverskaya Street 9, Moscow, Russia'),
    ('Lars Andersen',      'Passport', '214503879', '+45 20 55 01 23',  'lars.andersen@gmail.com',    'Norrebrogade 41, Copenhagen, Denmark'),
    ('Ingrid Svensson',    'Passport', '87012364',  '+46 70 555 01 47', 'ingrid.svensson@gmail.com',  'Drottninggatan 12, Stockholm, Sweden'),
    ('Park Jin-ho',        'Passport', 'M45219033', '+82 10 5550 0166', 'jinho.park@gmail.com',       'Gangnam-gu, Seoul, South Korea'),
    ('Omar Hassan',        'Passport', 'A29104457', '+20 100 555 0171', 'omar.hassan@gmail.com',      'Zamalek, Cairo, Egypt'),
    ('Layla Haddad',       'Passport', 'T3391840',  '+962 79 555 0148', 'layla.haddad@gmail.com',     'Abdoun, Amman, Jordan'),
    ('Abdullah Al-Qahtani','Passport', 'P5530217',  '+966 55 555 0183', 'a.alqahtani@gmail.com',      'Al Hamra District, Jeddah, Saudi Arabia'),
    ('Mariam Al-Kuwari',   'Passport', '77031254',  '+974 5555 0191',   'mariam.kuwari@gmail.com',    'West Bay, Doha, Qatar'),
    ('Hassan Al-Balushi',  'Passport', '05412876',  '+968 9555 0127',   'hassan.balushi@gmail.com',   'Al Khuwair, Muscat, Oman'),
    ('Aisha Rahman',       'Passport', 'A31208476', '+60 12 555 0139',  'aisha.rahman@gmail.com',     'Bangsar, Kuala Lumpur, Malaysia'),
    ('Thomas Wright',      'Passport', 'LA225614',  '+64 21 555 0116',  'thomas.wright@gmail.com',    '27 Queen Street, Auckland, New Zealand');


-- ---------------------------------------------------------------------
-- 5. Reservations, rooms, invoices, payments and live room statuses
-- ---------------------------------------------------------------------

DO $res$
DECLARE
    v_today      DATE := CURRENT_DATE;
    v_attempts   INT  := 3600;

    -- lookup arrays
    v_guest_ids  INT[];
    v_fd_all     INT[];   -- every front-desk employee
    v_fd_active  INT[];   -- front desk excluding the two who leave at the end
    v_leavers    TEXT[] := ARRAY['kamran.akbar', 'mehwish.rafiq'];
    v_manager    INT;
    v_it_admin   INT;
    v_maint      TEXT[] := ARRAY['305', '504', '607'];   -- out of service today, so never booked from today onward
    pk_cities    TEXT[] := ARRAY['Karachi','Karachi','Lahore','Islamabad','Rawalpindi','Peshawar','Quetta',
                                 'Multan','Faisalabad','Hyderabad','Sialkot','Gujranwala','Sukkur','Gwadar'];
    intl_cities  TEXT[] := ARRAY['Dubai','London','Riyadh','Jeddah','Doha','Toronto','Istanbul','Manchester',
                                 'Kuala Lumpur','Abu Dhabi','Muscat','New York','Frankfurt','Singapore'];

    -- per-reservation working variables
    i            INT;
    u            DOUBLE PRECISION;
    v_start      DATE;
    v_nights     INT;
    v_end        DATE;
    v_gc         INT;
    v_status     TEXT;
    v_chan       TEXT;
    v_channel_id INT;
    v_emp        INT;
    v_lead       INT;
    v_created    TIMESTAMP;
    v_cancelled  TIMESTAMP;
    v_guest      INT;
    v_idtype     TEXT;
    v_from       TEXT;
    v_dest       TEXT;
    v_rooms      TEXT[];
    v_room       TEXT;
    v_cap        INT;
    v_c          INT;
    v_extra      BOOLEAN;
    v_factor     NUMERIC;
    v_res_id     INT;

    -- invoice / payment variables
    v_r          RECORD;
    v_src        TEXT;
    v_pct        NUMERIC;
    v_tax        NUMERIC;
    v_inv        INT;
    v_total      NUMERIC;
    v_plan       TEXT;
    v_amts       NUMERIC[];
    v_first      NUMERIC;
    v_method     TEXT;
    v_pay_ts     TIMESTAMP;
    k            INT;
    n_res        INT;
    n_inv        INT;
    n_pay        INT;
BEGIN
    PERFORM setseed(0.42);

    SELECT array_agg(guest_id ORDER BY guest_id) INTO v_guest_ids FROM guest;

    SELECT array_agg(e.employee_id ORDER BY e.employee_id),
           array_agg(e.employee_id ORDER BY e.employee_id) FILTER (WHERE e.username <> ALL (v_leavers))
      INTO v_fd_all, v_fd_active
      FROM employee e JOIN staff_role sr ON sr.role_id = e.role_id
     WHERE sr.role_name = 'Front Desk';

    SELECT e.employee_id INTO v_manager
      FROM employee e JOIN staff_role sr ON sr.role_id = e.role_id
     WHERE sr.role_name = 'Manager' ORDER BY e.employee_id LIMIT 1;

    SELECT e.employee_id INTO v_it_admin
      FROM employee e JOIN staff_role sr ON sr.role_id = e.role_id
     WHERE sr.role_name = 'IT Admin' ORDER BY e.employee_id LIMIT 1;

    -- ---------- 5a. reservations + their rooms ----------
    FOR i IN 1..v_attempts LOOP

        -- stay dates: from 120 days ago to 45 days ahead
        v_start := v_today + (floor(random() * 166)::INT - 120);
        u := random();
        v_nights := CASE WHEN u < .18 THEN 1 WHEN u < .50 THEN 2 WHEN u < .74 THEN 3 WHEN u < .86 THEN 4
                         WHEN u < .93 THEN 5 WHEN u < .97 THEN 6 ELSE 7 + floor(random() * 4)::INT END;
        v_end := v_start + v_nights;

        -- status follows from the dates
        IF v_end <= v_today THEN
            u := random();
            v_status := CASE WHEN u < .90 THEN 'Checked-Out' WHEN u < .96 THEN 'Cancelled' ELSE 'No-Show' END;
        ELSIF v_start < v_today OR (v_start = v_today AND random() < .6) THEN
            v_status := 'Checked-In';
        ELSE
            v_status := CASE WHEN random() < .93 THEN 'Confirmed' ELSE 'Cancelled' END;
        END IF;

        -- booking channel (walk-ins only happen on the day, and never cancel / no-show)
        u := random();
        v_chan := CASE WHEN u < .18 THEN 'Walk-in' WHEN u < .35 THEN 'Phone'
                       WHEN u < .70 THEN 'Website' ELSE 'Channel Manager' END;
        IF v_chan = 'Walk-in' AND (v_start > v_today OR v_status IN ('Cancelled', 'No-Show')) THEN
            v_chan := 'Phone';
        END IF;
        SELECT channel_id INTO v_channel_id FROM booking_channel WHERE channel_name = v_chan;

        -- when it was booked
        v_lead := CASE v_chan WHEN 'Walk-in' THEN 0
                              WHEN 'Phone'   THEN 1 + floor(random() * 21)::INT
                              WHEN 'Website' THEN 2 + floor(random() * 58)::INT
                              ELSE                2 + floor(random() * 88)::INT END;
        v_created := LEAST((v_start - v_lead)::TIMESTAMP + interval '8 hours' + random() * interval '14 hours',
                           LOCALTIMESTAMP - interval '10 minutes');

        -- processing employee (BR10): walk-in / phone only. Staff who left are used
        -- only for bookings made before the 60-day attendance window.
        IF v_chan IN ('Walk-in', 'Phone') THEN
            IF v_created::DATE < v_today - 60 THEN
                v_emp := v_fd_all[1 + floor(random() * array_length(v_fd_all, 1))::INT];
            ELSE
                v_emp := v_fd_active[1 + floor(random() * array_length(v_fd_active, 1))::INT];
            END IF;
        ELSE
            v_emp := NULL;
        END IF;

        -- guest (repeat customers: low ids are picked far more often)
        v_guest := v_guest_ids[1 + floor(power(random(), 1.6) * array_length(v_guest_ids, 1))::INT];
        SELECT id_type INTO v_idtype FROM guest WHERE guest_id = v_guest;

        -- party size
        u := random();
        v_gc := CASE WHEN u < .30 THEN 1 WHEN u < .70 THEN 2 WHEN u < .80 THEN 3 WHEN u < .90 THEN 4
                     WHEN u < .97 THEN 5 + floor(random() * 2)::INT ELSE 7 + floor(random() * 2)::INT END;

        -- choose rooms until capacity covers the party (BR5); sometimes one extra room
        IF v_gc >= 3 THEN
            SELECT rm.room_number, rt.capacity INTO v_room, v_c
              FROM room rm JOIN room_type rt ON rt.room_type_id = rm.room_type_id
             WHERE rt.capacity >= LEAST(v_gc, 4)
               AND (v_end <= v_today OR rm.room_number <> ALL (v_maint))
             ORDER BY random() LIMIT 1;
        ELSE
            SELECT rm.room_number, rt.capacity INTO v_room, v_c
              FROM room rm JOIN room_type rt ON rt.room_type_id = rm.room_type_id
             WHERE (v_end <= v_today OR rm.room_number <> ALL (v_maint))
             ORDER BY random() LIMIT 1;
        END IF;
        v_rooms := ARRAY[v_room];
        v_cap   := v_c;
        v_extra := (v_gc >= 2 AND random() < 0.12);

        LOOP
            EXIT WHEN array_length(v_rooms, 1) >= 4;
            IF v_cap >= v_gc AND NOT v_extra THEN EXIT; END IF;
            SELECT rm.room_number, rt.capacity INTO v_room, v_c
              FROM room rm JOIN room_type rt ON rt.room_type_id = rm.room_type_id
             WHERE rm.room_number <> ALL (v_rooms)
               AND (v_end <= v_today OR rm.room_number <> ALL (v_maint))
             ORDER BY random() LIMIT 1;
            v_rooms := v_rooms || v_room;
            v_cap   := v_cap + v_c;
            v_extra := FALSE;
        END LOOP;
        v_gc := GREATEST(LEAST(v_gc, v_cap), array_length(v_rooms, 1));

        -- BR7 only checks Confirmed / Checked-In reservations, so historical
        -- (Checked-Out) stays must be kept apart here explicitly.
        IF v_status IN ('Confirmed', 'Checked-In', 'Checked-Out') THEN
            IF EXISTS (SELECT 1
                         FROM reservation_room rr
                         JOIN reservation r ON r.reservation_id = rr.reservation_id
                        WHERE rr.room_number = ANY (v_rooms)
                          AND r.status IN ('Confirmed', 'Checked-In', 'Checked-Out')
                          AND v_start < r.check_out_date
                          AND v_end   > r.check_in_date) THEN
                CONTINUE;
            END IF;
        END IF;

        -- trip details, only recorded once the guest has checked in (BR9)
        v_from := NULL; v_dest := NULL;
        IF v_status IN ('Checked-In', 'Checked-Out') THEN
            IF v_idtype = 'Passport' THEN
                v_from := intl_cities[1 + floor(random() * array_length(intl_cities, 1))::INT];
                v_dest := CASE WHEN random() < .55 THEN v_from
                               ELSE intl_cities[1 + floor(random() * array_length(intl_cities, 1))::INT] END;
            ELSE
                v_from := pk_cities[1 + floor(random() * array_length(pk_cities, 1))::INT];
                v_dest := CASE WHEN random() < .55 THEN v_from
                               ELSE pk_cities[1 + floor(random() * array_length(pk_cities, 1))::INT] END;
            END IF;
        END IF;

        v_cancelled := NULL;
        IF v_status = 'Cancelled' THEN
            v_cancelled := v_created + random() * (LEAST(v_start::TIMESTAMP, LOCALTIMESTAMP - interval '1 minute') - v_created);
        END IF;

        -- the audit trigger reads who is acting from this setting
        PERFORM set_config('app.current_employee_id', COALESCE(v_emp::TEXT, ''), TRUE);

        INSERT INTO reservation (guest_id, channel_id, employee_id, check_in_date, check_out_date, guest_count,
                                 arriving_from, destination, status, created_at, cancelled_at)
        VALUES (v_guest, v_channel_id, v_emp, v_start, v_end, v_gc,
                v_from, v_dest, v_status, v_created, v_cancelled)
        RETURNING reservation_id INTO v_res_id;

        -- BR6: the nightly rate is frozen at booking time. Older bookings use older,
        -- lower rates so the frozen-rate behaviour is visible in the data.
        v_factor := CASE WHEN v_start < v_today - 90 THEN 0.92
                         WHEN v_start < v_today - 30 THEN 0.96
                         ELSE 1.00 END;

        INSERT INTO reservation_room (reservation_id, room_number, rate_applied)
        SELECT v_res_id, rm.room_number, ROUND(rt.base_rate * v_factor / 100.0) * 100
          FROM room rm JOIN room_type rt ON rt.room_type_id = rm.room_type_id
         WHERE rm.room_number = ANY (v_rooms);
    END LOOP;

    SELECT COUNT(*) INTO n_res FROM reservation;

    -- ---------- 5b. loyalty status by number of stays: top 6% Platinum, next 14% Gold, next 25% Silver ----------
    PERFORM set_config('app.current_employee_id', v_manager::TEXT, TRUE);

    UPDATE guest g
       SET loyalty_status = CASE WHEN s.pr < .06 THEN 'Platinum'
                                 WHEN s.pr < .20 THEN 'Gold'
                                 WHEN s.pr < .45 THEN 'Silver'
                                 ELSE 'None' END
      FROM (SELECT guest_id,
                   percent_rank() OVER (ORDER BY COUNT(*) DESC, guest_id) AS pr
              FROM reservation
             WHERE status IN ('Checked-Out', 'Checked-In')
             GROUP BY guest_id) s
     WHERE s.guest_id = g.guest_id;

    -- ---------- 5c. invoices (BR11) and payments (BR13, BR14) ----------
    n_inv := 0; n_pay := 0;
    FOR v_r IN
        SELECT r.reservation_id, r.check_out_date, g.loyalty_status
          FROM reservation r
          JOIN guest g ON g.guest_id = r.guest_id
         WHERE r.status = 'Checked-Out'
         ORDER BY r.reservation_id
    LOOP
        -- one discount at most (BR13)
        u := random();
        v_src := NULL; v_pct := 0;
        IF v_r.loyalty_status <> 'None' AND u < .55 THEN
            v_src := 'Loyalty';
            v_pct := CASE v_r.loyalty_status WHEN 'Silver' THEN 5 WHEN 'Gold' THEN 10 ELSE 15 END;
        ELSIF u < .67 THEN
            v_src := 'Marketing';  v_pct := (ARRAY[10, 15])[1 + floor(random() * 2)::INT];
        ELSIF u < .75 THEN
            v_src := 'Government'; v_pct := (ARRAY[5, 10])[1 + floor(random() * 2)::INT];
        ELSIF u < .88 THEN
            v_src := 'Bank';       v_pct := (ARRAY[10, 15, 20])[1 + floor(random() * 3)::INT];
        END IF;

        -- the tax rate in force at the time is stored on each invoice (BR11)
        v_tax := CASE WHEN v_r.check_out_date < v_today - 60 THEN 13.00 ELSE 15.00 END;

        PERFORM set_config('app.current_employee_id',
                           v_fd_active[1 + floor(random() * array_length(v_fd_active, 1))::INT]::TEXT, TRUE);

        INSERT INTO invoice (reservation_id, issue_date, tax_percent, discount_source, discount_percent)
        VALUES (v_r.reservation_id, v_r.check_out_date, v_tax, v_src, v_pct)
        RETURNING invoice_id INTO v_inv;
        n_inv := n_inv + 1;

        SELECT total_amount INTO v_total FROM v_invoice_summary WHERE invoice_id = v_inv;

        -- payment plan: recent invoices are more often unpaid / partly paid
        u := random();
        IF v_r.check_out_date >= v_today - 3 THEN
            v_plan := CASE WHEN u < .25 THEN 'unpaid' WHEN u < .45 THEN 'partial'
                           WHEN u < .75 THEN 'split'  ELSE 'single' END;
        ELSE
            v_plan := CASE WHEN u < .02 THEN 'unpaid' WHEN u < .06 THEN 'partial'
                           WHEN u < .40 THEN 'split'  ELSE 'single' END;
        END IF;

        IF v_plan = 'unpaid' THEN
            v_amts := ARRAY[]::NUMERIC[];
        ELSIF v_plan = 'partial' THEN
            v_amts := ARRAY[ROUND((v_total * (0.30 + random() * 0.50))::NUMERIC, 2)];
        ELSIF v_plan = 'split' THEN
            v_first := ROUND((v_total * (0.40 + random() * 0.30))::NUMERIC, 2);
            v_amts  := ARRAY[v_first, v_total - v_first];
        ELSE
            v_amts := ARRAY[v_total];
        END IF;

        FOR k IN 1..COALESCE(array_length(v_amts, 1), 0) LOOP
            -- a Bank discount is only valid when paid by credit card (BR13)
            v_method := CASE WHEN v_src = 'Bank' THEN 'Credit Card'
                             ELSE (ARRAY['Cash', 'Credit Card', 'Credit Card', 'Bank Transfer'])[1 + floor(random() * 4)::INT] END;
            v_pay_ts := LEAST(v_r.check_out_date::TIMESTAMP + interval '10 hours' + random() * interval '3 hours'
                                  + (CASE WHEN k > 1 THEN floor(random() * 3)::INT ELSE 0 END) * interval '1 day',
                              LOCALTIMESTAMP - interval '1 minute');

            INSERT INTO payment (invoice_id, amount, payment_method, payment_date, reference_no)
            VALUES (v_inv, v_amts[k], v_method, v_pay_ts,
                    CASE v_method
                        WHEN 'Credit Card'   THEN 'CC-' || to_char(v_pay_ts, 'YYMMDD') || '-'
                                                  || lpad(floor(random() * 1000000)::INT::TEXT, 6, '0')
                        WHEN 'Bank Transfer' THEN 'IBFT-' || lpad(floor(random() * 10000000000)::BIGINT::TEXT, 10, '0')
                    END);
            n_pay := n_pay + 1;
        END LOOP;
    END LOOP;

    -- ---------- 5d. live room statuses (BR4) ----------
    PERFORM set_config('app.current_employee_id', v_manager::TEXT, TRUE);

    -- guests in-house
    UPDATE room SET status = 'Occupied'
     WHERE room_number IN (SELECT rr.room_number
                             FROM reservation_room rr
                             JOIN reservation r ON r.reservation_id = rr.reservation_id
                            WHERE r.status = 'Checked-In');

    -- rooms vacated today are being cleaned
    UPDATE room SET status = 'Cleaning'
     WHERE status = 'Available'
       AND room_number IN (SELECT rr.room_number
                             FROM reservation_room rr
                             JOIN reservation r ON r.reservation_id = rr.reservation_id
                            WHERE r.status = 'Checked-Out' AND r.check_out_date = v_today);

    -- three rooms are out of service (they were kept free of current/future bookings above)
    UPDATE room SET status = 'Maintenance' WHERE room_number = ANY (v_maint);

    -- ---------- 5e. deactivations (BR3: records are never deleted) ----------
    PERFORM set_config('app.current_employee_id', v_it_admin::TEXT, TRUE);
    UPDATE employee SET is_active = FALSE WHERE username = ANY (v_leavers);

    PERFORM set_config('app.current_employee_id', v_manager::TEXT, TRUE);
    UPDATE guest SET is_active = FALSE
     WHERE guest_id IN (SELECT g.guest_id
                          FROM guest g
                         WHERE NOT EXISTS (SELECT 1 FROM reservation r
                                            WHERE r.guest_id = g.guest_id
                                              AND r.status IN ('Confirmed', 'Checked-In'))
                         ORDER BY random() LIMIT 5);

    RAISE NOTICE 'Seed: % reservations, % invoices, % payments.', n_res, n_inv, n_pay;
END
$res$;


-- ---------------------------------------------------------------------
-- 6. Attendance: last 60 days (today included), recorded by an HR Officer
--    Front desk rotates shifts and gets one day off a week; everyone else
--    works Morning shifts on weekdays (Manager also Saturday).
--    Shifts: Morning 07:00-15:00, Evening 15:00-23:00, Night 23:00-07:00.
-- ---------------------------------------------------------------------

DO $att$
DECLARE
    v_today   DATE := CURRENT_DATE;
    v_hr      INT;
    v_leavers TEXT[] := ARRAY['kamran.akbar', 'mehwish.rafiq'];
    v_emp     RECORD;
    d         INT;
    v_day     DATE;
    v_isodow  INT;
    v_shift   TEXT;
    v_hour    INT;
    v_start   TIMESTAMP;
    v_in      TIMESTAMP;
    v_out     TIMESTAMP;
    v_status  TEXT;
    u         DOUBLE PRECISION;
    n_att     INT := 0;
BEGIN
    PERFORM setseed(0.42);

    SELECT e.employee_id INTO v_hr
      FROM employee e JOIN staff_role sr ON sr.role_id = e.role_id
     WHERE sr.role_name = 'HR Officer' ORDER BY e.employee_id LIMIT 1;
    PERFORM set_config('app.current_employee_id', v_hr::TEXT, TRUE);

    FOR d IN 0..59 LOOP
        v_day    := v_today - d;
        v_isodow := EXTRACT(ISODOW FROM v_day)::INT;

        FOR v_emp IN
            SELECT e.employee_id, sr.role_name,
                   row_number() OVER (PARTITION BY sr.role_name ORDER BY e.employee_id) AS idx
              FROM employee e
              JOIN staff_role sr ON sr.role_id = e.role_id
             WHERE e.username <> ALL (v_leavers)
             ORDER BY e.employee_id
        LOOP
            IF v_emp.role_name = 'Front Desk' THEN
                -- one rotating day off per week; shift changes weekly
                CONTINUE WHEN ((EXTRACT(DOY FROM v_day)::INT + v_emp.idx) % 7) = 0;
                v_shift := (ARRAY['Morning', 'Evening', 'Night'])[1 + ((v_emp.idx + (d / 7)) % 3)::INT];
            ELSIF v_emp.role_name = 'Manager' THEN
                CONTINUE WHEN v_isodow = 7;
                v_shift := 'Morning';
            ELSE
                CONTINUE WHEN v_isodow IN (6, 7);
                v_shift := 'Morning';
            END IF;

            v_hour  := CASE v_shift WHEN 'Morning' THEN 7 WHEN 'Evening' THEN 15 ELSE 23 END;
            v_start := v_day::TIMESTAMP + v_hour * interval '1 hour';

            -- today: only shifts that have already started
            CONTINUE WHEN d = 0 AND v_start > LOCALTIMESTAMP;

            u := random();
            IF d > 0 AND u < .06 THEN
                v_status := 'Absent';
                v_in := NULL; v_out := NULL;
            ELSE
                IF u < .14 THEN
                    v_status := 'Late';
                    v_in := v_start + (15 + floor(random() * 46)::INT) * interval '1 minute';
                ELSE
                    v_status := 'Present';
                    v_in := v_start + (floor(random() * 21)::INT - 10) * interval '1 minute';
                END IF;
                v_out := CASE WHEN d = 0 THEN NULL      -- still on shift
                              ELSE v_start + interval '8 hours' + (floor(random() * 41)::INT - 10) * interval '1 minute' END;
            END IF;

            INSERT INTO attendance (employee_id, work_date, shift_type, clock_in, clock_out, status)
            VALUES (v_emp.employee_id, v_day, v_shift, v_in, v_out, v_status);
            n_att := n_att + 1;
        END LOOP;
    END LOOP;

    RAISE NOTICE 'Seed: % attendance rows.', n_att;
END
$att$;

COMMIT;
