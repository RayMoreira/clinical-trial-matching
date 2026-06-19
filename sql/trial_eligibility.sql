-- ============================================================================
-- trial_eligibility.sql
-- ----------------------------------------------------------------------------
-- BUSINESS GOAL
--   Identify EHR patients who are eligible for a clinical trial. This is the
--   core task in the job posting: participant identification from EHRs and
--   clinical trial matching.
--
-- TRIAL SCENARIO (fictional but clinically plausible)
--   A therapy study for HYPERTENSION in adults with OBESITY.
--
--   INCLUSION criteria:
--     (1) Age between 18 and 75 at the recruitment index date
--     (2) Active hypertension diagnosis (condition with no stop date)
--     (3) Most recent BMI >= 30 (obesity)
--
--   EXCLUSION criteria:
--     (4) Deceased
--     (5) Current smoker (protocol safety)
--
-- SQL TECHNIQUES
--   * CTEs (WITH) to break the logic into readable steps
--   * ROW_NUMBER() window function to grab the MOST RECENT value of measures
--     that change over time (BMI, smoking status)
--   * JOIN / LEFT JOIN across multiple EHR tables
--   * COALESCE for null handling
--   * Age computed from the birth date
--
-- NOTE: the index date ('2022-12-01') matches the extraction window of this
--       synthetic dataset. In production this would be CURRENT_DATE.
-- ============================================================================

WITH
-- Step 1: each patient's most recent BMI -----------------------------------
-- observations holds the full history, so a patient has many BMI rows.
-- ROW_NUMBER() orders newest first and flags the latest as rn = 1.
latest_bmi AS (
    SELECT
        patient,
        CAST(value AS REAL) AS bmi,
        ROW_NUMBER() OVER (
            PARTITION BY patient
            ORDER BY date DESC
        ) AS rn
    FROM observations
    WHERE description = 'Body Mass Index'
),

-- Step 2: each patient's most recent smoking status ------------------------
latest_smoking AS (
    SELECT
        patient,
        value AS smoking_status,
        ROW_NUMBER() OVER (
            PARTITION BY patient
            ORDER BY date DESC
        ) AS rn
    FROM observations
    WHERE description LIKE '%smoking status%'
),

-- Step 3: patients with ACTIVE hypertension --------------------------------
-- In Synthea a condition with a null STOP is still active.
active_hypertension AS (
    SELECT DISTINCT patient
    FROM conditions
    WHERE description = 'Hypertension'
      AND stop IS NULL
)

-- Final step: apply every criterion ----------------------------------------
SELECT
    p.id                                                       AS patient_id,
    p.first || ' ' || p.last                                   AS patient_name,
    p.gender,
    CAST((julianday('2022-12-01') - julianday(p.birthdate))
         / 365.25 AS INT)                                      AS age,
    ROUND(b.bmi, 1)                                            AS latest_bmi,
    COALESCE(s.smoking_status, 'Unknown')                      AS smoking_status
FROM patients p
    -- inclusion (2): must have active hypertension -> INNER JOIN filters out
    JOIN active_hypertension h ON h.patient = p.id
    -- inclusion (3): must have a recorded BMI
    JOIN latest_bmi b ON b.patient = p.id AND b.rn = 1
    -- smoking may be missing; LEFT JOIN keeps the patient
    LEFT JOIN latest_smoking s ON s.patient = p.id AND s.rn = 1
WHERE
    p.deathdate IS NULL                                  -- exclusion (4)
    AND b.bmi >= 30                                      -- inclusion (3)
    AND CAST((julianday('2022-12-01') - julianday(p.birthdate))
             / 365.25 AS INT) BETWEEN 18 AND 75          -- inclusion (1)
    AND COALESCE(s.smoking_status, '') <> 'Current every day smoker' -- excl (5)
ORDER BY b.bmi DESC;
