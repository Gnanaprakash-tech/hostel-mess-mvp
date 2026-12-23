-- =====================================================================
-- Security rules (Row-Level Security). Run AFTER 01_schema.sql.
-- The Data API is open to the internet: these rules are the only lock.
-- Default = nobody can read or write. Each policy below opens one door.
-- =====================================================================

-- Make sure logged-in users can reach the tables (the policies then decide which rows)
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO authenticated;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO authenticated;

-- Turn on RLS everywhere and give the admin full access
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['hostel','user_account','inout_log','attendance_report','weekly_menu','daily_menu',
    'menu_change_log','meal_waste','meal_feedback','general_feedback','holiday_calendar','college_event',
    'outing_schedule','weather_log','audit_log'] LOOP
    EXECUTE format('ALTER TABLE %I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('CREATE POLICY admin_all ON %I FOR ALL TO authenticated USING (app_role() = ''admin'') WITH CHECK (app_role() = ''admin'')', t);
  END LOOP;
END $$;

-- Everyone who is logged in can read these (menu, calendar, info, hostels)
CREATE POLICY read_all ON hostel            FOR SELECT TO authenticated USING (app_role() IS NOT NULL);
CREATE POLICY read_all ON weekly_menu       FOR SELECT TO authenticated USING (app_role() IS NOT NULL);
CREATE POLICY read_all ON daily_menu        FOR SELECT TO authenticated USING (app_role() IS NOT NULL);
CREATE POLICY read_all ON holiday_calendar  FOR SELECT TO authenticated USING (app_role() IS NOT NULL);
CREATE POLICY read_all ON outing_schedule   FOR SELECT TO authenticated USING (app_role() IS NOT NULL);
CREATE POLICY read_all ON weather_log       FOR SELECT TO authenticated USING (app_role() IS NOT NULL);
CREATE POLICY read_shown ON college_event   FOR SELECT TO authenticated USING (app_role() IS NOT NULL AND show_on_website);

-- Everyone can read their own account row
CREATE POLICY read_own ON user_account FOR SELECT TO authenticated USING (auth_user_id = auth.user_id());

-- Watchman: add and read gate entries. Mess manager can read them (students count).
CREATE POLICY watchman_insert ON inout_log FOR INSERT TO authenticated WITH CHECK (app_role() = 'watchman' AND entered_by = app_user_id());
CREATE POLICY watchman_read   ON inout_log FOR SELECT TO authenticated USING (app_role() IN ('watchman','mess_manager'));

-- Hostel rep: only their own hostel and year
CREATE POLICY rep_read   ON attendance_report FOR SELECT TO authenticated
  USING (app_role() = 'mess_manager' OR (app_role() = 'hostel_rep' AND hostel_id = app_hostel() AND year_of_study = app_year()));
CREATE POLICY rep_insert ON attendance_report FOR INSERT TO authenticated
  WITH CHECK (app_role() = 'hostel_rep' AND hostel_id = app_hostel() AND year_of_study = app_year() AND entered_by = app_user_id());
CREATE POLICY rep_update ON attendance_report FOR UPDATE TO authenticated
  USING (app_role() = 'hostel_rep' AND hostel_id = app_hostel() AND year_of_study = app_year())
  WITH CHECK (app_role() = 'hostel_rep' AND hostel_id = app_hostel() AND year_of_study = app_year());

-- Mess manager: menu changes and food waste
CREATE POLICY mm_menu_insert ON daily_menu FOR INSERT TO authenticated WITH CHECK (app_role() = 'mess_manager');
CREATE POLICY mm_menu_update ON daily_menu FOR UPDATE TO authenticated USING (app_role() = 'mess_manager') WITH CHECK (app_role() = 'mess_manager');
CREATE POLICY mm_log_insert  ON menu_change_log FOR INSERT TO authenticated WITH CHECK (app_role() = 'mess_manager' AND changed_by = app_user_id());
CREATE POLICY mm_log_read    ON menu_change_log FOR SELECT TO authenticated USING (app_role() = 'mess_manager');
CREATE POLICY mm_waste_read   ON meal_waste FOR SELECT TO authenticated USING (app_role() = 'mess_manager');
CREATE POLICY mm_waste_insert ON meal_waste FOR INSERT TO authenticated WITH CHECK (app_role() = 'mess_manager' AND entered_by = app_user_id());
CREATE POLICY mm_waste_update ON meal_waste FOR UPDATE TO authenticated USING (app_role() = 'mess_manager') WITH CHECK (app_role() = 'mess_manager');

-- Students: write and read their own reviews; mess manager can read all reviews
CREATE POLICY student_review_insert ON meal_feedback FOR INSERT TO authenticated WITH CHECK (app_role() = 'student' AND student_id = app_user_id());
CREATE POLICY student_review_update ON meal_feedback FOR UPDATE TO authenticated USING (app_role() = 'student' AND student_id = app_user_id()) WITH CHECK (student_id = app_user_id());
CREATE POLICY review_read ON meal_feedback FOR SELECT TO authenticated USING (student_id = app_user_id() OR app_role() = 'mess_manager');
CREATE POLICY student_sugg_insert ON general_feedback FOR INSERT TO authenticated WITH CHECK (app_role() = 'student' AND student_id = app_user_id());
CREATE POLICY student_sugg_read   ON general_feedback FOR SELECT TO authenticated USING (student_id = app_user_id());
