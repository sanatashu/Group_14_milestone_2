SET search_path TO pt_studio_group_14;

-- ---------------------------------------------------------------------
-- Cleanup
-- ---------------------------------------------------------------------
DELETE FROM workout_session WHERE session_id IN (101, 102);

-- ===============================================================================================================================
-- PART 1: SUCCESSFUL TRANSACTION
-- Record Alex's session on 2025-10-30: one session, two exercises, six sets.
-- ===============================================================================================================================

-- Why one unit of work: a logged session is only meaningful as a whole.
-- The exercise rows need the session row (foreign key), and the set rows
-- need the exercise rows. If the script stopped halfway we would be left
-- with a session with no sets, or exercises with half their sets,
-- which would make Q1.3 training volume wrong. Wrapping every insert in
-- one transaction makes it all-or-nothing: either Sara's full log is
-- saved, or none of it is.

BEGIN;

-- Step 1: the session (parent row).
INSERT INTO workout_session
    (session_id, client_id, session_date, start_time, end_time,
     attendance_type, status, program_id, phase_index, trainer_id,
     presession_notes, postsession_notes)
VALUES
    (101, 1, DATE '2025-10-30', TIME '16:00', TIME '17:00',
     'in-person', 'attended', 1, NULL, 1,
     'Back feels fine this week.',
     'Clean deadlift lockout. Hit 385 for a single.');

-- Step 2: the exercises performed in that session.
INSERT INTO session_exercise_performed
    (session_id, exercise_name, exercise_order, status, notes)
VALUES
    (101, 'Deadlift',    1, 'completed', 'Worked up to a new single.'),
    (101, 'Bench Press', 2, 'completed', NULL);

-- Step 3: the sets for each exercise.
INSERT INTO session_exercise_performed_set
    (session_id, exercise_name, set_count, reps, weight_lbs, note)
VALUES
    (101, 'Deadlift',    1, 5, 225, NULL),
    (101, 'Deadlift',    2, 3, 315, NULL),
    (101, 'Deadlift',    3, 1, 385, 'PR!'),
    (101, 'Bench Press', 1, 5, 185, NULL),
    (101, 'Bench Press', 2, 5, 205, NULL),
    (101, 'Bench Press', 3, 5, 225, NULL);

-- Step 4: commit. Everything above becomes permanent in one step.
COMMIT;

-- Step 5: after the commit, the session is visible to every connection.
-- Expected: 1 | 2 | 6
SELECT
    (SELECT COUNT(*) FROM workout_session                  WHERE session_id = 101) AS sessions,
    (SELECT COUNT(*) FROM session_exercise_performed       WHERE session_id = 101) AS exercises,
    (SELECT COUNT(*) FROM session_exercise_performed_set   WHERE session_id = 101) AS sets;


-- ===============================================================================================================================
-- PART 2: ROLLED-BACK TRANSACTION
-- Start recording Jordan's session on 2025-10-26. The second set has a negative weight,
-- which breaks a CHECK constraint, so the whole session must be undone.
-- ===============================================================================================================================

BEGIN;

-- Step 1: the session row. This one is valid and succeeds.
INSERT INTO workout_session
    (session_id, client_id, session_date, start_time, attendance_type,
     status, program_id, phase_index, trainer_id, presession_notes)
VALUES
    (102, 2, DATE '2025-10-26', TIME '10:00',
     'in-person', 'attended', 2, NULL, 1,
     'Knee feels better today.');

-- Step 2: one valid exercise. Also succeeds.
INSERT INTO session_exercise_performed
    (session_id, exercise_name, exercise_order, status)
VALUES
    (102, 'DB Standing OHP', 1, 'completed');

-- Step 3: the sets. Set 2 has a typo, -12 lbs, which violates
-- CHECK (weight_lbs > 0) on session_exercise_performed_set.
-- Expected error:
--   ERROR: new row for relation "session_exercise_performed_set" violates
--   check constraint "session_exercise_performed_set_weight_lbs_check"
-- The insert is wrapped in a DO block that catches the error and prints it
-- as a NOTICE (see the Messages tab in pgAdmin). Without the wrapper, the
-- error aborts the whole transaction and clients such as pgAdmin skip the
-- rest of the script, including the ROLLBACK, so it could not carry on.
-- The statement still fails on the constraint; only the handling differs.
DO $$
BEGIN
    INSERT INTO session_exercise_performed_set
        (session_id, exercise_name, set_count, reps, weight_lbs)
    VALUES
        (102, 'DB Standing OHP', 1, 10,  12),
        (102, 'DB Standing OHP', 2, 10, -12);
EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'Caught: %', SQLERRM;
END $$;

-- Step 4: the failed insert is undone
-- Expected: 1 | 1 | 0
SELECT
    (SELECT COUNT(*) FROM workout_session                  WHERE session_id = 102) AS sessions,
    (SELECT COUNT(*) FROM session_exercise_performed       WHERE session_id = 102) AS exercises,
    (SELECT COUNT(*) FROM session_exercise_performed_set   WHERE session_id = 102) AS sets;

-- Step 5: undo everything in this transaction
ROLLBACK;

-- Step 6: prove nothing from the failed session was saved.
-- Expected: 0, 0, 0
SELECT 'workout_session' AS table_name, COUNT(*) AS rows_for_session_102
FROM workout_session WHERE session_id = 102
UNION ALL
SELECT 'session_exercise_performed', COUNT(*)
FROM session_exercise_performed WHERE session_id = 102
UNION ALL
SELECT 'session_exercise_performed_set', COUNT(*)
FROM session_exercise_performed_set WHERE session_id = 102;

-- Step 7: the committed session from Part 1 is untouched, and Jordan still
-- has only the one seeded session (id 3).
-- Expected: 2 rows: Jordan T. 2025-10-19 (id 3) and Alex M. 2025-10-30 (id 101).
SELECT c.client_name, ws.session_id, ws.session_date, ws.status
FROM workout_session ws
JOIN client c ON c.client_id = ws.client_id
WHERE ws.session_id IN (3, 101, 102)
ORDER BY ws.session_id;
