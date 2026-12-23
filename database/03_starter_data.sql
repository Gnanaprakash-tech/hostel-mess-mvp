-- Starter data. Run AFTER 02_security.sql.
INSERT INTO hostel (hostel_id, name, type, total_capacity) VALUES
  ('H1', 'Boys Hostel', 'Boys', 500),
  ('H2', 'Girls Hostel', 'Girls', 400);

-- Girls outing: Monday = 4th year (76), Wednesday = 3rd year (count not known yet), Thursday = 2nd year (87)
INSERT INTO outing_schedule (hostel_id, year_of_study, day_of_week, meal_type, outing_count) VALUES
  ('H2', 4, 'Monday',    'Dinner', 76),
  ('H2', 3, 'Wednesday', 'Dinner', NULL),
  ('H2', 2, 'Thursday',  'Dinner', 87);

-- ---------------------------------------------------------------------
-- TEST USERS (do this after creating the logins, see README step 4).
-- Replace each 'PASTE-AUTH-ID' with the user's ID shown in Neon Console > Auth > Users.
-- ---------------------------------------------------------------------
-- INSERT INTO user_account (auth_user_id, name, login_id, role, hostel_id, year_of_study) VALUES
--   ('PASTE-AUTH-ID', 'Admin',        'admin',     'admin',        NULL, NULL),
--   ('PASTE-AUTH-ID', 'Watchman',     'watchman',  'watchman',     NULL, NULL),
--   ('PASTE-AUTH-ID', 'Mess Manager', 'manager',   'mess_manager', NULL, NULL),
--   ('PASTE-AUTH-ID', 'Rep 3rd year', 'rep3',      'hostel_rep',   'H2', 3),
--   ('PASTE-AUTH-ID', 'Test Student', 'student1',  'student',      'H1', 2);
