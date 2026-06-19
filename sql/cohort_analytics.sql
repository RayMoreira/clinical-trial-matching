-- ============================================================================
-- cohort_analytics.sql
-- ----------------------------------------------------------------------------
-- A set of analytical queries over the EHR population. They produce the kind
-- of metrics that feed dashboards (Tableau / Power BI) and recruitment
-- reports -- responsibilities listed in the job posting.
--
-- Each query is self-contained and labeled with a header.
-- ============================================================================


-- ----------------------------------------------------------------------------
-- Q1. Population demographics: count and mean age by gender and race
-- ----------------------------------------------------------------------------
-- Shows: multi-dimensional GROUP BY, aggregation, age computation.
SELECT
    p.gender,
    p.race,
    COUNT(*)                                                    AS n_patients,
    ROUND(AVG((julianday('2022-12-01') - julianday(p.birthdate))
              / 365.25), 1)                                     AS avg_age
FROM patients p
GROUP BY p.gender, p.race
ORDER BY n_patients DESC;


-- ----------------------------------------------------------------------------
-- Q2. Top 15 most frequent active diagnoses
-- ----------------------------------------------------------------------------
-- Shows: filtering, distinct patient count, ranking.
-- Counts DISTINCT patients (not rows), which is the correct clinical metric.
SELECT
    c.description                                               AS condition,
    COUNT(DISTINCT c.patient)                                   AS n_patients
FROM conditions c
WHERE c.stop IS NULL
GROUP BY c.description
ORDER BY n_patients DESC
LIMIT 15;


-- ----------------------------------------------------------------------------
-- Q3. Hypertension prevalence by age band
-- ----------------------------------------------------------------------------
-- Shows: CTE, CASE for age banding, LEFT JOIN to keep patients without the
-- diagnosis, computed ratio.
WITH patient_age AS (
    SELECT
        p.id,
        CAST((julianday('2022-12-01') - julianday(p.birthdate))
             / 365.25 AS INT)                                   AS age
    FROM patients p
),
age_banded AS (
    SELECT
        id,
        CASE
            WHEN age < 30 THEN '18-29'
            WHEN age < 45 THEN '30-44'
            WHEN age < 60 THEN '45-59'
            WHEN age < 75 THEN '60-74'
            ELSE '75+'
        END AS age_band
    FROM patient_age
),
htn_patients AS (
    SELECT DISTINCT patient FROM conditions
    WHERE description = 'Hypertension' AND stop IS NULL
)
SELECT
    a.age_band,
    COUNT(*)                                                    AS total_patients,
    COUNT(h.patient)                                            AS with_hypertension,
    ROUND(100.0 * COUNT(h.patient) / COUNT(*), 1)               AS pct_prevalence
FROM age_banded a
LEFT JOIN htn_patients h ON h.patient = a.id
GROUP BY a.age_band
ORDER BY a.age_band;


-- ----------------------------------------------------------------------------
-- Q4. Monthly clinical encounter trend (potential recruitment touchpoints)
-- ----------------------------------------------------------------------------
-- Shows: extracting year-month from a date, time-based aggregation.
SELECT
    substr(e.start, 1, 7)                                       AS year_month,
    COUNT(*)                                                    AS n_encounters,
    COUNT(DISTINCT e.patient)                                   AS n_unique_patients
FROM encounters e
WHERE e.start >= '2021-01-01'
GROUP BY substr(e.start, 1, 7)
ORDER BY year_month;


-- ----------------------------------------------------------------------------
-- Q5. Most recent mean blood pressure of hypertensive patients
-- ----------------------------------------------------------------------------
-- Shows: window functions, manual pivot of systolic/diastolic, joining the
-- clinical metric to the cohort of interest.
WITH bp AS (
    SELECT
        patient,
        description,
        CAST(value AS REAL) AS val,
        ROW_NUMBER() OVER (
            PARTITION BY patient, description ORDER BY date DESC
        ) AS rn
    FROM observations
    WHERE description IN ('Systolic Blood Pressure', 'Diastolic Blood Pressure')
),
latest_bp AS (
    SELECT
        patient,
        MAX(CASE WHEN description = 'Systolic Blood Pressure'  THEN val END) AS systolic,
        MAX(CASE WHEN description = 'Diastolic Blood Pressure' THEN val END) AS diastolic
    FROM bp
    WHERE rn = 1
    GROUP BY patient
)
SELECT
    ROUND(AVG(lb.systolic), 1)   AS avg_systolic,
    ROUND(AVG(lb.diastolic), 1)  AS avg_diastolic,
    COUNT(*)                     AS n_patients
FROM latest_bp lb
JOIN (
    SELECT DISTINCT patient FROM conditions
    WHERE description = 'Hypertension' AND stop IS NULL
) h ON h.patient = lb.patient;
