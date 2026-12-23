-- =====================================================================
-- Hostel Mess MVP - PostgreSQL schema (Neon)
-- Run this first in the Neon SQL Editor. 15 tables. Manual data entry only.
-- =====================================================================

CREATE OR REPLACE FUNCTION set_updated_at() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN NEW.updated_at = now(); RETURN NEW; END $$;

-- ---------- PEOPLE ----------
CREATE TABLE hostel (
    hostel_id       text PRIMARY KEY,                       -- 'H1', 'H2'
    name            text NOT NULL,
    type            text NOT NULL CHECK (type IN ('Boys','Girls')),
    total_capacity  integer NOT NULL
);

CREATE TABLE user_account (
    user_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    auth_user_id   text UNIQUE,                             -- the Neon Auth user id (JWT "sub")
    name           text NOT NULL,
    login_id       text UNIQUE NOT NULL,                    -- roll number or username
    role           text NOT NULL CHECK (role IN ('student','hostel_rep','mess_manager','watchman','admin')),
    hostel_id      text REFERENCES hostel(hostel_id),
    year_of_study  smallint CHECK (year_of_study BETWEEN 1 AND 4),
    is_active      boolean NOT NULL DEFAULT true,
    created_at     timestamptz NOT NULL DEFAULT now()
);

-- Helpers used by security rules and defaults (who is calling?)
CREATE OR REPLACE FUNCTION app_user_id() RETURNS bigint LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v bigint;
BEGIN SELECT user_id INTO v FROM user_account WHERE auth_user_id = auth.user_id() AND is_active; RETURN v; END $$;

CREATE OR REPLACE FUNCTION app_role() RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v text;
BEGIN SELECT role INTO v FROM user_account WHERE auth_user_id = auth.user_id() AND is_active; RETURN v; END $$;

CREATE OR REPLACE FUNCTION app_hostel() RETURNS text LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v text;
BEGIN SELECT hostel_id INTO v FROM user_account WHERE auth_user_id = auth.user_id() AND is_active; RETURN v; END $$;

CREATE OR REPLACE FUNCTION app_year() RETURNS smallint LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v smallint;
BEGIN SELECT year_of_study INTO v FROM user_account WHERE auth_user_id = auth.user_id() AND is_active; RETURN v; END $$;

-- ---------- STUDENTS COUNT ----------
-- Watchman types the TOTAL IN / OUT since 5 PM yesterday (from the logbook), any time.
-- The database does the subtraction (trigger below):
--   slot_in = total_in - previous total_in      slot_out = total_out - previous total_out
--   hostel_count = previous hostel_count + slot_in - slot_out
-- log_date = the day of the readings (6 AM, 10 AM and 5 PM readings of one day share a date).
CREATE TABLE inout_log (
    log_id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    hostel_id      text NOT NULL REFERENCES hostel(hostel_id),
    log_date       date NOT NULL,
    log_time       time NOT NULL,
    slot           text NOT NULL CHECK (slot IN ('Night','Morning','Day','Custom')),
    day_type       text NOT NULL DEFAULT 'Normal' CHECK (day_type IN ('Normal','Before holiday','After holiday')),
    total_in       integer NOT NULL CHECK (total_in >= 0),
    total_out      integer NOT NULL CHECK (total_out >= 0),
    opening_count  integer,                                  -- only for the very first entry ever
    slot_in        integer,                                  -- filled by trigger
    slot_out       integer,                                  -- filled by trigger
    hostel_count   integer,                                  -- students inside, filled by trigger
    note           text,
    entered_by     bigint NOT NULL DEFAULT app_user_id() REFERENCES user_account(user_id),
    entered_at     timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_inout ON inout_log (hostel_id, log_date, log_time);

CREATE OR REPLACE FUNCTION inout_calc() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE p inout_log%ROWTYPE; base_in int := 0; base_out int := 0; base_count int;
BEGIN
  IF EXISTS (SELECT 1 FROM inout_log WHERE hostel_id = NEW.hostel_id AND log_date = NEW.log_date AND log_time >= NEW.log_time) THEN
    RAISE EXCEPTION 'A later or same-time entry already exists for this hostel and date. Ask the admin to correct it.';
  END IF;

  SELECT * INTO p FROM inout_log
   WHERE hostel_id = NEW.hostel_id AND log_date = NEW.log_date AND log_time < NEW.log_time
   ORDER BY log_time DESC LIMIT 1;

  IF FOUND THEN
    base_in := p.total_in; base_out := p.total_out; base_count := p.hostel_count;
  ELSE
    SELECT hostel_count INTO base_count FROM inout_log
     WHERE hostel_id = NEW.hostel_id AND log_date < NEW.log_date
     ORDER BY log_date DESC, log_time DESC LIMIT 1;
    IF base_count IS NULL THEN base_count := NEW.opening_count; END IF;
    IF base_count IS NULL THEN
      RAISE EXCEPTION 'This is the first entry for this hostel. Please type the opening count (students inside now).';
    END IF;
  END IF;

  IF NEW.total_in < base_in OR NEW.total_out < base_out THEN
    RAISE EXCEPTION 'Total IN/OUT cannot be lower than the previous entry (previous: IN %, OUT %).', base_in, base_out;
  END IF;

  NEW.slot_in := NEW.total_in - base_in;
  NEW.slot_out := NEW.total_out - base_out;
  NEW.hostel_count := base_count + NEW.slot_in - NEW.slot_out;
  RETURN NEW;
END $$;
CREATE TRIGGER trg_inout_calc BEFORE INSERT ON inout_log FOR EACH ROW EXECUTE FUNCTION inout_calc();

-- Year-wise count by the hostel representative (morning or night)
CREATE TABLE attendance_report (
    report_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    report_date      date NOT NULL,
    hostel_id        text NOT NULL REFERENCES hostel(hostel_id),
    year_of_study    smallint NOT NULL CHECK (year_of_study BETWEEN 1 AND 4),
    session          text NOT NULL CHECK (session IN ('Morning','Night')),
    present_count    integer NOT NULL CHECK (present_count >= 0),
    absent_count     integer NOT NULL CHECK (absent_count >= 0),
    on_outing_count  integer NOT NULL DEFAULT 0 CHECK (on_outing_count >= 0),
    remarks          text,
    entered_by       bigint NOT NULL DEFAULT app_user_id() REFERENCES user_account(user_id),
    entered_at       timestamptz NOT NULL DEFAULT now(),
    updated_at       timestamptz NOT NULL DEFAULT now(),
    UNIQUE (report_date, hostel_id, year_of_study, session)
);
CREATE TRIGGER trg_attendance_upd BEFORE UPDATE ON attendance_report FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- ---------- MENU ----------
CREATE TABLE weekly_menu (
    day_of_week  text NOT NULL CHECK (day_of_week IN ('Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday')),
    meal_type    text NOT NULL CHECK (meal_type IN ('Breakfast','Lunch','Dinner')),
    items        text NOT NULL,
    PRIMARY KEY (day_of_week, meal_type)
);

CREATE TABLE daily_menu (
    daily_menu_id  bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    menu_date      date NOT NULL,
    meal_type      text NOT NULL CHECK (meal_type IN ('Breakfast','Lunch','Dinner')),
    items          text NOT NULL,
    is_changed     boolean NOT NULL DEFAULT false,
    change_reason  text,
    updated_by     bigint REFERENCES user_account(user_id),
    updated_at     timestamptz NOT NULL DEFAULT now(),
    UNIQUE (menu_date, meal_type)
);
CREATE TRIGGER trg_daily_menu_upd BEFORE UPDATE ON daily_menu FOR EACH ROW EXECUTE FUNCTION set_updated_at();

CREATE TABLE menu_change_log (
    change_id   bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    menu_date   date NOT NULL,
    meal_type   text NOT NULL CHECK (meal_type IN ('Breakfast','Lunch','Dinner')),
    old_items   text,
    new_items   text NOT NULL,
    reason      text,
    changed_by  bigint NOT NULL DEFAULT app_user_id() REFERENCES user_account(user_id),
    changed_at  timestamptz NOT NULL DEFAULT now()
);

-- ---------- FOOD WASTE (mess manager) ----------
CREATE TABLE meal_waste (
    waste_id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    meal_date          date NOT NULL,
    hostel_id          text NOT NULL REFERENCES hostel(hostel_id),
    meal_type          text NOT NULL CHECK (meal_type IN ('Breakfast','Lunch','Dinner')),
    cooked_for         integer NOT NULL CHECK (cooked_for >= 0),
    leftover_students  integer NOT NULL CHECK (leftover_students >= 0),
    leftover_kg        numeric(6,1),
    students_ate       integer GENERATED ALWAYS AS (cooked_for - leftover_students) STORED,
    note               text,
    entered_by         bigint NOT NULL DEFAULT app_user_id() REFERENCES user_account(user_id),
    entered_at         timestamptz NOT NULL DEFAULT now(),
    updated_at         timestamptz NOT NULL DEFAULT now(),
    CHECK (leftover_students <= cooked_for),
    UNIQUE (meal_date, hostel_id, meal_type)
);
CREATE TRIGGER trg_waste_upd BEFORE UPDATE ON meal_waste FOR EACH ROW EXECUTE FUNCTION set_updated_at();

-- ---------- STUDENT FEEDBACK ----------
CREATE TABLE meal_feedback (
    feedback_id        bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    meal_date          date NOT NULL,
    meal_type          text NOT NULL CHECK (meal_type IN ('Breakfast','Lunch','Dinner')),
    student_id         bigint NOT NULL DEFAULT app_user_id() REFERENCES user_account(user_id),
    taste_rating       smallint NOT NULL CHECK (taste_rating BETWEEN 1 AND 5),
    quantity_feedback  text NOT NULL CHECK (quantity_feedback IN ('Too little','Enough','Too much')),
    comment            text CHECK (char_length(comment) <= 500),
    created_at         timestamptz NOT NULL DEFAULT now(),
    UNIQUE (meal_date, meal_type, student_id)
);

CREATE TABLE general_feedback (
    gfeedback_id  bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    student_id    bigint NOT NULL DEFAULT app_user_id() REFERENCES user_account(user_id),
    category      text NOT NULL DEFAULT 'Other' CHECK (category IN ('Food','Hostel','Mess','Other')),
    message       text NOT NULL,
    is_anonymous  boolean NOT NULL DEFAULT false,
    status        text NOT NULL DEFAULT 'New' CHECK (status IN ('New','Seen','Resolved')),
    admin_reply   text,
    created_at    timestamptz NOT NULL DEFAULT now(),
    resolved_at   timestamptz
);

-- ---------- INFORMATION SHOWN ON THE WEBSITE ----------
CREATE TABLE holiday_calendar (
    holiday_id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    holiday_date        date NOT NULL,
    name                text NOT NULL,
    type                text NOT NULL CHECK (type IN ('National','Religious','College','Local')),
    is_college_holiday  boolean NOT NULL DEFAULT true,
    UNIQUE (holiday_date, name)
);

CREATE TABLE college_event (
    event_id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    title            text NOT NULL,
    description      text,
    event_type       text NOT NULL CHECK (event_type IN ('Symposium','Function','Exam','Cultural','Sports','Notice')),
    department       text,
    start_date       date NOT NULL,
    end_date         date NOT NULL,
    meal_not_needed  text NOT NULL DEFAULT 'None' CHECK (meal_not_needed IN ('None','Breakfast','Lunch','Dinner')),
    show_on_website  boolean NOT NULL DEFAULT true,
    created_by       bigint NOT NULL DEFAULT app_user_id() REFERENCES user_account(user_id),
    created_at       timestamptz NOT NULL DEFAULT now(),
    CHECK (end_date >= start_date)
);

-- Girls outing: Monday = 4th year, Wednesday = 3rd year, Thursday = 2nd year, dinner.
-- No outing if that date is a college holiday.
CREATE TABLE outing_schedule (
    outing_id      bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    hostel_id      text NOT NULL REFERENCES hostel(hostel_id),
    year_of_study  smallint NOT NULL CHECK (year_of_study BETWEEN 1 AND 4),
    day_of_week    text NOT NULL CHECK (day_of_week IN ('Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday')),
    meal_type      text NOT NULL DEFAULT 'Dinner' CHECK (meal_type IN ('Breakfast','Lunch','Dinner')),
    outing_count   integer,
    is_active      boolean NOT NULL DEFAULT true,
    UNIQUE (hostel_id, year_of_study, day_of_week)
);

CREATE TABLE weather_log (
    weather_id    bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    log_date      date NOT NULL,
    fetched_at    timestamptz NOT NULL DEFAULT now(),
    weather_type  text NOT NULL CHECK (weather_type IN ('Sunny','Rainy','Windy','Cold')),
    temp_c        numeric(4,1),
    rainfall_mm   numeric(5,1),
    wind_kmh      numeric(5,1),
    source        text NOT NULL DEFAULT 'open-meteo'
);
CREATE INDEX idx_weather ON weather_log (log_date, fetched_at);

-- ---------- ADMIN ----------
CREATE TABLE audit_log (
    audit_id    bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id     bigint NOT NULL DEFAULT app_user_id() REFERENCES user_account(user_id),
    action      text NOT NULL,
    table_name  text NOT NULL,
    record_id   bigint,
    old_value   jsonb,
    new_value   jsonb,
    created_at  timestamptz NOT NULL DEFAULT now()
);

-- ---------- VIEW: review summary per meal ----------
CREATE VIEW v_meal_review_summary WITH (security_invoker = true) AS
SELECT meal_date, meal_type,
       count(*)                                              AS total_reviews,
       round(avg(taste_rating), 2)                           AS average_stars,
       count(*) FILTER (WHERE quantity_feedback = 'Too little') AS said_too_little,
       count(*) FILTER (WHERE quantity_feedback = 'Too much')   AS said_too_much
FROM meal_feedback
GROUP BY meal_date, meal_type;
