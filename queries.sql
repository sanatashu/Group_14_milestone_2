SET search_path TO pt_studio_group_14;

-- Q1.1 Last Time: "What did Alex do last time?"
-- Find alex's most recent attended session date then list the exercises. Left join keeps ones that have no logged sets.

SELECT
    c.client_name,
    ws.session_date,
    sep.exercise_name,
    sep.status,
    s.set_count as set_num,
    s.reps,
    s.weight_lbs,
    s.note
    FROM workout_session ws
    JOIN client c ON c.client_id = ws.client_id
    JOIN session_exercise_performed sep ON sep.session_id = ws.session_id
    LEFT JOIN session_exercise_performed_set s
        ON  s.session_id = sep.session_id
        AND s.exercise_name = sep.exercise_name
	WHERE c.client_name = 'Alex M.'
	AND ws.session_date = ( SELECT MAX(ws2.session_date)
							FROM workout_session ws2
						    WHERE ws2.client_id = ws.client_id
							AND ws2.status = 'attended');
-- Expected Result 
--   client_name | session_date | exercise_name   | status      | set_num | reps | weight_lbs | note
--   Alex M.     | 2025-10-16   | KB Goblet Squat | substituted | 1       | 10   | 53.00      | NULL
--   Alex M.     | 2025-10-16   | KB Goblet Squat | substituted | 2       | 10   | 53.00      | NULL
--   Alex M.     | 2025-10-16   | KB Goblet Squat | substituted | 3       | 10   | 53.00      | NULL
--   Alex M.     | 2025-10-16   | Deadlift        | completed   | 1       | 5    | 135.00     | NULL
--   Alex M.     | 2025-10-16   | Deadlift        | completed   | 2       | 5    | 225.00     | NULL
--   Alex M.     | 2025-10-16   | Deadlift        | completed   | 3       | 3    | 315.00     | NULL
--   Alex M.     | 2025-10-16   | Deadlift        | completed   | 4       | 5    | 365.00     | NULL
--   Alex M.     | 2025-10-16   | Deadlift        | completed   | 5       | 3    | 375.00     | PR!
--   Alex M.     | 2025-10-16   | Bench Press     | completed   | 1       | 8    | 135.00     | NULL
--   Alex M.     | 2025-10-16   | Bench Press     | completed   | 2       | 5    | 185.00     | NULL
--   Alex M.     | 2025-10-16   | Bench Press     | completed   | 3       | 5    | 225.00     | NULL
--   Alex M.     | 2025-10-16   | Bench Press     | completed   | 4       | 5    | 225.00     | NULL
--   Alex M.     | 2025-10-16   | Barbell Row     | completed   | 1       | 8    | 135.00     | NULL
--   Alex M.     | 2025-10-16   | Barbell Row     | completed   | 2       | 8    | 185.00     | NULL
--   Alex M.     | 2025-10-16   | Barbell Row     | completed   | 3       | 8    | 185.00     | NULL

-- Q1.2 Program Progress: "How much of each program is done?"
-- For each client/program, we get the plannes sessions by weeks x (in person + online). Counts attended sessions in the program and divides by planned to get percent complete.

SELECT
    c.client_name,
    p.program_name,
    p.duration_weeks * (p.planned_in_person_sessions + p.planned_online_sessions) AS planned_sessions,
    COUNT(ws.session_id) AS sessions_logged,
    ROUND(100.0 * COUNT(ws.session_id) / (p.duration_weeks * (p.planned_in_person_sessions + p.planned_online_sessions)), 1) AS percent_complete
	FROM program_status ps
	JOIN client c ON c.client_id = ps.client_id
	JOIN program p ON p.program_id = ps.program_id
	LEFT JOIN workout_session ws
	    ON  ws.client_id  = ps.client_id
	    AND ws.program_id = ps.program_id
	    AND ws.status     = 'attended'
	GROUP BY c.client_name, p.program_name, p.duration_weeks,
	         p.planned_in_person_sessions, p.planned_online_sessions
	ORDER BY percent_complete DESC, c.client_name;
-- Expected Result 
--   client_name | program_name                     | planned_sessions | sessions_logged | percent_complete
--   Jordan T.   | 8-Week Body Recomp & Toning      | 16               | 1               | 6.3
--   Alex M.     | 12-Week Heavy Strength Build     | 36               | 1               | 2.8
--   Maya L.     | 4-Week L Knee Stability Phase 1  | 12               | 0               | 0.0


-- Q1.3 Training Volume: "How hard was each session?"
-- Decision on bodyweight: set with no load still counts toward sets and reps but adds 0 lbs to total vol.
-- Joins each attended session to its sets and adds the sums per session.
SELECT
    c.client_name,
    ws.session_date,
    COUNT(s.set_count) FILTER (WHERE s.set_status = 'completed') AS completed_sets,
    COALESCE(SUM(s.reps), 0) AS total_reps,
    COALESCE(SUM(s.reps * COALESCE(s.weight_lbs, 0)), 0) AS total_volume_lbs
	FROM workout_session ws
	JOIN client c ON c.client_id = ws.client_id
	LEFT JOIN session_exercise_performed_set s ON s.session_id = ws.session_id
	WHERE ws.status = 'attended'
	GROUP BY ws.session_id, c.client_name, ws.session_date
	ORDER BY ws.session_date, c.client_name;
-- Expected Result 
--   client_name | session_date | completed_sets | total_reps | total_volume_lbs
--   Alex M.     | 2025-10-16   | 15             | 98         | 15580.00
--   Sam R.      | 2025-10-18   | 8              | 86         | 1800.00
--   Jordan T.   | 2025-10-19   | 9              | 102        | 2160.00


-- Q1.4 Jordan's Trend: "Show Jordan she's getting results."
-- Lists Jordan's check in measurements. Do a window function that takes the first value of each metric
-- and subtracts it by the first value of it's metric to find the difference


SELECT
    c.client_name,
    e.checkin_date,
    m.metric_name,
    mm.measurement,
    mm.unit,
    mm.measurement - FIRST_VALUE(mm.measurement) OVER (PARTITION BY m.metric_name, m.side ORDER BY e.checkin_date) AS change_since_first
	FROM progress_checkin_entry e
	JOIN client c ON c.client_id = e.client_id
	JOIN progress_checkin_entry_metric m ON m.checkin_id = e.checkin_id
	JOIN progress_checkin_entry_metric_measured mm
	    ON  mm.checkin_id  = m.checkin_id
	    AND mm.metric_name = m.metric_name
	    AND mm.side        = m.side
	WHERE c.client_name = 'Jordan T.' AND e.checkin_date IS NOT NULL
	ORDER BY e.checkin_date, m.metric_name;
-- Expected Result
--   client_name | checkin_date | metric_name | measurement | unit | change_since_first
--   Jordan T.   | 2025-11-03   | Body Weight | 192.00      | lbs  | 0.00
--   Jordan T.   | 2025-11-03   | Hips        | 41.00       | in   | 0.00
--   Jordan T.   | 2025-11-03   | Waist       | 36.00       | in   | 0.00
--   Jordan T.   | 2025-11-17   | Body Weight | 189.00      | lbs  | -3.00
--   Jordan T.   | 2025-11-17   | Hips        | 40.50       | in   | -0.50
--   Jordan T.   | 2025-11-17   | Waist       | 35.50       | in   | -0.50
--   Jordan T.   | 2025-12-15   | Body Weight | 184.00      | lbs  | -8.00
--   Jordan T.   | 2025-12-15   | Hips        | 39.50       | in   | -1.50
--   Jordan T.   | 2025-12-15   | Waist       | 34.50       | in   | -1.50


-- Q1.5 Goal Tracker: "How far away am I?"
-- We don't have a formal "goals" table so we must construct a temporary one. 
-- goals are found from free text in intake_info.goal_notes and program_phase.phase_exercise_notes
-- goals are entered by hand
-- After goals are entered, we get netric values which merges lifts and body measurements into one value so we can compare it to the states goals. 

WITH goals (client_name, metric_name, target_value, target_change, goal_source) AS (
    VALUES
        ('Alex M.',   'Deadlift',    375,  NULL, 'Phase 2 note: target DL 375 lbs by Wk 8'),
        ('Alex M.',   'Deadlift',    385,  NULL, 'Phase 3 note: test DL PR 385+ lbs'),
        ('Jordan T.', 'Body Weight', NULL, -20,  'Intake goal: lose 20 lbs')
),
metric_values AS (
    SELECT
        e.client_id,
        m.metric_name,
        e.checkin_date,
        e.checkin_type,
        COALESCE(sr.weight_lbs, mm.measurement) AS value
    FROM progress_checkin_entry e
    JOIN progress_checkin_entry_metric m ON m.checkin_id = e.checkin_id
    LEFT JOIN progress_checkin_entry_metric_set_rep sr
        ON  sr.checkin_id  = m.checkin_id
        AND sr.metric_name = m.metric_name
        AND sr.side        = m.side
    LEFT JOIN progress_checkin_entry_metric_measured mm
        ON  mm.checkin_id  = m.checkin_id
        AND mm.metric_name = m.metric_name
        AND mm.side        = m.side
),
starting AS (
    SELECT client_id, metric_name, value AS start_value
    FROM metric_values
    WHERE checkin_type = 'baseline'
),
latest AS (
    SELECT DISTINCT ON (client_id, metric_name) client_id, metric_name, checkin_date AS latest_date, value AS latest_value
    FROM metric_values
    WHERE checkin_date IS NOT NULL
    ORDER BY client_id, metric_name, checkin_date DESC
)

SELECT
    g.client_name,
    g.metric_name,
    g.goal_source,
    COALESCE(g.target_value, st.start_value + g.target_change) AS target_value,
    st.start_value,
    l.latest_value,
    l.latest_date,
    ROUND(100.0 * (l.latest_value - st.start_value) / (COALESCE(g.target_value, st.start_value + g.target_change) - st.start_value), 1) AS pct_of_the_way
	FROM goals g
	JOIN client c ON c.client_name = g.client_name
	JOIN starting st
	    ON  st.client_id   = c.client_id
	    AND st.metric_name = g.metric_name
	JOIN latest l
	    ON  l.client_id   = c.client_id
	    AND l.metric_name = g.metric_name
	ORDER BY g.client_name, target_value;
-- Expected Result
--   client_name | metric_name | goal_source                                  | target_value | start_value | latest_value | latest_date | pct_of_the_way
--   Alex M.     | Deadlift    | Phase 2 note: target DL 375 lbs by Wk 8      | 375          | 360.00      | 385.00       | 2025-10-30  | 166.7
--   Alex M.     | Deadlift    | Phase 3 note: test DL PR 385+ lbs            | 385          | 360.00      | 385.00       | 2025-10-30  | 100.0
--   Jordan T.   | Body Weight | Intake goal: lose 20 lbs                     | 172.00       | 192.00      | 184.00       | 2025-12-15  | 40.0



-- Q1.6 Changed Exercises: "Which clients keep having to change their workout?"
-- Checks all exercises from attended sessions to check for any status that is not completed or planned and logs them.

SELECT
    c.client_name,
    sep.exercise_name,
    sep.status AS change_type,
    sep.substituted_for,
    COUNT(*) AS times_changed
	FROM client c
	JOIN workout_session ws ON ws.client_id = c.client_id
	JOIN session_exercise_performed sep ON sep.session_id = ws.session_id
	WHERE ws.status = 'attended' AND sep.status NOT IN ('completed', 'planned')
	GROUP BY c.client_name, sep.exercise_name, sep.status, sep.substituted_for
	HAVING COUNT(*) >= 1
	ORDER BY times_changed DESC, c.client_name, sep.exercise_name;
-- Expected Result
--   client_name | exercise_name       | change_type | substituted_for | times_changed
--   Alex M.     | KB Goblet Squat     | substituted | Back Squat      | 1
--   Jordan T.   | Forward Lunge       | scratched   | NULL            | 1
--   Jordan T.   | TRX Assisted Squat  | substituted | Forward Lunge   | 1
--   Sam R.      | Dumbbell RDL        | stopped     | NULL            | 1
