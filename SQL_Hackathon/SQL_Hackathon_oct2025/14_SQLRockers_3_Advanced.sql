
--==============================================================
--*******Important ******----------
/* we are updating the amount column NULL values extracted from logged_food column. 
-- this step we are adding it to the Advanced (Category 3) file as we have created UDF to do this. 
as next file please execute 14_SQLRockers_Advanced.sql file after cleanign file executed.*/

---Cateegery 3-----
/* 1Create a PostgreSQL function to extract numeric portion amounts from logged_food, handling fractions
(e.g., 1/2) and whole numbers and update in the amount column.*/

CREATE OR REPLACE FUNCTION fn_update_amount_from_foodlog()
RETURNS VOID AS $$
DECLARE
    rec RECORD;
    frac TEXT;
    num TEXT;
    numerator NUMERIC;
    denominator NUMERIC;
BEGIN
    FOR rec IN
        SELECT ctid, logged_food
        FROM foodlog
        WHERE amount IS NULL
    LOOP
        -- Ignore numbers at start followed by " like 12"
        IF rec.logged_food ~ '^\s*[0-9]+\"' THEN
            CONTINUE;
        END IF;

        -- 1️ Look for fraction anywhere
        frac := (SELECT (regexp_match(rec.logged_food, '([0-9]+/[0-9]+)'))[1]);
        IF frac IS NOT NULL THEN
            numerator := split_part(frac,'/',1)::NUMERIC;
            denominator := split_part(frac,'/',2)::NUMERIC;
            UPDATE foodlog
            SET amount = ROUND(numerator/denominator,2)
            WHERE ctid = rec.ctid;
            CONTINUE;
        END IF;

        -- 2️ Look for first whole number anywhere
        num := (SELECT (regexp_match(rec.logged_food, '([0-9]+)'))[1]);
        IF num IS NOT NULL THEN
            UPDATE foodlog
            SET amount = num::NUMERIC
            WHERE ctid = rec.ctid;
        END IF;
    END LOOP;
END;
$$ LANGUAGE plpgsql;

select * from fn_update_amount_from_foodlog()

---- the below patient has an amount null and after calling the function it updated the amount extracted from logged food.
select patientid, logged_food,amount,unit from foodlog where unit is null and  patientid in (6,15,16)
------------------
/* 2: How does the crosstab matrix help analyze patterns of glucose control 
by bucketing values into defined ranges for all patient days?*/
CREATE EXTENSION IF NOT EXISTS tablefunc;

CREATE MATERIALIZED VIEW glucose_matrix_crosstab AS
WITH matrix_raw AS (
  SELECT * FROM crosstab(
    $$SELECT patientid || '_' || dexcom_date AS patient_day_key,
             CASE width_bucket(glucosevalue, 70, 180, 5)
               WHEN 1 THEN '70–92'
               WHEN 2 THEN '92–114'
               WHEN 3 THEN '114–136'
               WHEN 4 THEN '136–158'
               WHEN 5 THEN '158–180'
             END AS glucose_range,
             COUNT(*) AS reading_count
      FROM public.dexcom
      WHERE glucosevalue BETWEEN 70 AND 180
      GROUP BY patientid, Dexcom_date, glucose_range
      ORDER BY patient_day_key, glucose_range$$,

    $$SELECT unnest(ARRAY['70–92', '92–114', '114–136', '136–158', '158–180'])$$
  ) AS ct(
    patient_day_key TEXT,
    "70–92" INT,    "92–114" INT,    "114–136" INT,    "136–158" INT,    "158–180" INT ))

SELECT 
  d.patientid,
  d.day,
  m."70–92",  m."92–114",  m."114–136",  m."136–158",  m."158–180",
  CASE
    WHEN COALESCE(m."158–180", 0) > 0 AND COALESCE(m."70–92", 0) > 0 THEN 'Glucose Spike – High & Low'
    WHEN COALESCE(m."158–180", 0) > 0 THEN 'Glucose Spike – High'
    WHEN COALESCE(m."70–92", 0) > 0 THEN 'Glucose Spike – Low'
    WHEN COALESCE(m."92–114", 0) > 0 OR COALESCE(m."114–136", 0) > 0 OR COALESCE(m."136–158", 0) > 0 THEN 'Stable'
    ELSE 'Mixed'
  END AS status
FROM matrix_raw m
JOIN (
  SELECT DISTINCT patientid, dexcom_date AS day,
         patientid || '_' || dexcom_date AS patient_day_key
  FROM public.dexcom
) d ON m.patient_day_key = d.patient_day_key;

select * from glucose_matrix_crosstab;
----------
/*3.How can we identify and classify food streaks by patient, including duration, nutrient averages,
and behavioral tags like 'Weekly Habit' or 'Short-Term Repeat'?*/

WITH RECURSIVE food_streak AS (
  SELECT 
    patientid,     searched_food,     dateof AS streak_start, 
    dateof AS streak_end,     1 AS streak_length
  FROM foodlog  WHERE searched_food IS NOT NULL

  UNION ALL

  SELECT 
    f.patientid,     f.searched_food,     fs.streak_start, 
    f.dateof,     fs.streak_length + 1
  FROM foodlog f
  JOIN food_streak fs    ON f.patientid = fs.patientid
   AND f.searched_food = fs.searched_food
   AND f.dateof = fs.streak_end + INTERVAL '1 day'
)

-- Final summary with nutrient context
SELECT 
  fs.patientid,  fs.searched_food,  fs.streak_start,
  fs.streak_end,  fs.streak_length,
  CASE 
    WHEN fs.streak_length >= 7 THEN 'Weekly Habit'
    WHEN fs.streak_length BETWEEN 3 AND 6 THEN 'Short-Term Repeat'
    ELSE 'Irregular'
  END AS streak_type,
  ROUND(AVG(fl.calorie), 1) AS avg_calories,
  ROUND(AVG(fl.total_carb), 1) AS avg_carbs,
  ROUND(AVG(fl.protein), 1) AS avg_protein
FROM food_streak fs
JOIN foodlog fl
  ON fl.patientid = fs.patientid AND fl.searched_food = fs.searched_food
 AND fl.dateof BETWEEN fs.streak_start AND fs.streak_end
WHERE fs.streak_length >= 3
GROUP BY fs.patientid, fs.searched_food, fs.streak_start, fs.streak_end, fs.streak_length
ORDER BY fs.patientid, fs.searched_food, fs.streak_start;

-----------
/* 4.Create a pivot table showing the count of patients by gender across HbA1c
range buckets using a crosstab */
-- Enable the tablefunc extension for crosstab
CREATE EXTENSION IF NOT EXISTS tablefunc;

-- Final pivoted output: patient count per gender across HbA1c range buckets
SELECT * FROM crosstab(
  -- Source query: gender, labeled bucket, count
  $$SELECT gender,
           CASE width_bucket(hba1c, 5.3, 6.5, 5)
             WHEN 1 THEN '5.3–5.5'
             WHEN 2 THEN '5.5–5.7'
             WHEN 3 THEN '5.7–5.9'
             WHEN 4 THEN '5.9–6.1'
	 WHEN 5 THEN '6.1–6.4'
           END AS hba1c_range,
           COUNT(*) AS patient_count
    FROM demography
    GROUP BY gender, hba1c_range
    ORDER BY gender, hba1c_range$$,

  -- Category query: HbA1c range labels in order
  $$SELECT unnest(ARRAY['5.3–5.5', '5.5–5.7', '5.7–5.9', '5.9–6.1','6.1–6.4'])$$
) AS ct(
  gender TEXT,
  "5.3–5.5" INT,
  "5.5–5.7" INT,
  "5.7–5.9" INT,
  "5.9–6.1" INT,
  "6.1–6.4" INT
);
-------
/*5.Log high-risk biosignal events (HR, IBI, EDA) automatically into an audit table when they occur? */
-Step 1: Create the Audit Table

CREATE TABLE high_risk_audit (
  audit_id SERIAL PRIMARY KEY,
  patientid TEXT NOT NULL,
  event_date DATE NOT NULL,
  event_time TIME NOT NULL,
  remarks TEXT NOT NULL
);
--Step 2: Create Trigger Function
 
CREATE OR REPLACE FUNCTION log_high_risk_event()
RETURNS TRIGGER AS $$
BEGIN
  IF TG_TABLE_NAME = 'hr' THEN
    IF NEW.heartrate > 100 THEN
      INSERT INTO high_risk_audit (patientid, event_date, event_time, remarks)
      VALUES (NEW.patientid, NEW.hr_date, NEW.hr_time, 'heart rate > 100');
    END IF;

  ELSIF TG_TABLE_NAME = 'ibi' THEN
    IF NEW.ibi < 0.6 THEN
      INSERT INTO high_risk_audit (patientid, event_date, event_time, remarks)
      VALUES (NEW.patientid, NEW.ibi_date, NEW.ibi_time, 'ibi less than 0.6');
    END IF;

  ELSIF TG_TABLE_NAME = 'eda' THEN
    IF NEW.eda > 0.02 THEN
      INSERT INTO high_risk_audit (patientid, event_date, event_time, remarks)
      VALUES (NEW.patientid, NEW.eda_date, NEW.eda_time, 'eda greater than 0.02');
    END IF;
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;
--Step 3: Create Triggers on Signal Tables

-- Trigger for HR table
CREATE TRIGGER hr_audit_trigger
AFTER INSERT OR UPDATE ON hr
FOR EACH ROW
EXECUTE FUNCTION log_high_risk_event();

-- Trigger for IBI table
CREATE TRIGGER ibi_audit_trigger
AFTER INSERT OR UPDATE ON ibi
FOR EACH ROW
EXECUTE FUNCTION log_high_risk_event();

-- Trigger for EDA table
CREATE TRIGGER eda_audit_trigger
AFTER INSERT OR UPDATE ON eda
FOR EACH ROW
EXECUTE FUNCTION log_high_risk_event();

----- Testing

INSERT INTO HR (PATIENTID,HR_DATE,HR_TIME,HEARTRATE) VALUES (15,'01-11-2021','08:22:00',130.30);
SELECT * FROM HIGH_RISK_AUDIT;
INSERT INTO eda(PATIENTID,eda_date,eda_time,eda) VALUES (11,'2020-05-20','13:10:26',0.034);
SELECT * FROM HIGH_RISK_AUDIT;
INSERT INTO ibi (PATIENTID, IBI_DATE, IBI_TIME, IBI)VALUES (9, '2023-01-19', '11:29:30', 0.4);

SELECT * FROM HIGH_RISK_AUDIT;
-------
/*6.Develop stored procedure to generate summary of heart rate, Ibi and eda for a given patient id
and date range */
CREATE OR REPLACE PROCEDURE get_patient_signal_summary(
  IN p_patientid INT,
  IN p_start_date DATE,
  IN p_end_date DATE
)
LANGUAGE plpgsql
AS $$
DECLARE
  hr_min NUMERIC;
  hr_max NUMERIC;
  hr_avg NUMERIC;

  ibi_min NUMERIC;
  ibi_max NUMERIC;
  ibi_avg NUMERIC;

  eda_min NUMERIC;
  eda_max NUMERIC;
  eda_avg NUMERIC;
BEGIN
  -- Heart Rate Summary
  SELECT MIN(heartrate), MAX(heartrate), AVG(heartrate)
  INTO hr_min, hr_max, hr_avg
  FROM hr
  WHERE patientid = p_patientid
    AND hr_date BETWEEN p_start_date AND p_end_date;

  -- IBI Summary
  SELECT MIN(ibi), MAX(ibi), AVG(ibi)
  INTO ibi_min, ibi_max, ibi_avg
  FROM ibi
  WHERE patientid = p_patientid
    AND ibi_date BETWEEN p_start_date AND p_end_date;

  -- EDA Summary
  SELECT MIN(eda), MAX(eda), AVG(eda)
  INTO eda_min, eda_max, eda_avg
  FROM eda
  WHERE patientid = p_patientid
    AND eda_date BETWEEN p_start_date AND p_end_date;

  -- Output summary
  RAISE NOTICE 'Heart Rate → Min: %, Max: %, Avg: %', hr_min, hr_max, hr_avg;
  RAISE NOTICE 'IBI        → Min: %, Max: %, Avg: %', ibi_min, ibi_max, ibi_avg;
  RAISE NOTICE 'EDA        → Min: %, Max: %, Avg: %', eda_min, eda_max, eda_avg;
END;
$$;
—- Call Storeprocedure:
CALL get_patient_signal_summary(12, '2020-05-01', '2020-05-31');

---------
/* 7.Create a trigger that raises a notice when trying to insert a duplicate patiendid into 
the demography table. Provide a screenshot of the test result.*/
---Create the Trigger Function
CREATE OR REPLACE FUNCTION check_duplicate_patientid()
RETURNS TRIGGER AS $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM demography
    WHERE patientid = NEW.patientid
  ) THEN
    RAISE NOTICE 'Duplicate patientid % detected. Insert blocked.', NEW.patientid;
    RETURN NULL; -- Prevent insertion
  END IF;

  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

---Step 2: Create the Trigger
CREATE TRIGGER prevent_duplicate_patientid
BEFORE INSERT ON demography
FOR EACH ROW
EXECUTE FUNCTION check_duplicate_patientid();
--Step 3: Test the Trigger
INSERT INTO demography (patientid,gender,hba1c)
VALUES (13,'MALE',5.7);

-------
/*Question 8: Patient-specific outliers using Z-scores */

WITH stats AS (
  SELECT patientid,
         AVG(ibi) AS mu,
         STDDEV_SAMP(ibi) AS sigma
  FROM ibi
  GROUP BY patientid
)
SELECT 
    i.patientid, 
    i.ibi_date, 
    i.ibi_time, 
    i.ibi,
    ROUND((i.ibi - s.mu) / NULLIF(s.sigma, 0), 2) AS z_score
FROM ibi i
JOIN stats s USING (patientid)
WHERE ABS((i.ibi - s.mu) / NULLIF(s.sigma, 0)) >= 3
ORDER BY ABS((i.ibi - s.mu) / NULLIF(s.sigma, 0)) DESC;
------
/*9.Most frequent food per day */

WITH daily_counts AS (
  SELECT dateof, logged_food, COUNT(*) AS cnt
  FROM foodlog
  GROUP BY dateof, logged_food
),
day_totals AS (
  SELECT dateof, SUM(cnt) AS total_cnt
  FROM daily_counts
  GROUP BY dateof
),
ranked AS (
  SELECT d.dateof, d.logged_food, d.cnt, t.total_cnt,
         ROUND(100.0 * d.cnt / t.total_cnt, 2) AS pct_of_day,
         RANK() OVER (PARTITION BY d.dateof ORDER BY d.cnt DESC) AS rnk
  FROM daily_counts d
  JOIN day_totals t USING (dateof)
)
SELECT dateof, logged_food, cnt, pct_of_day
FROM ranked
WHERE rnk = 1
ORDER BY dateof;

----------
/*10. Time gaps between consecutive entries (per day) */

WITH daily_counts AS (
  SELECT patientid, dateof, logged_food, COUNT(*) AS cnt
  FROM foodlog
  GROUP BY patientid, dateof, logged_food
),
day_totals AS (
  SELECT patientid, dateof, SUM(cnt) AS total_cnt
  FROM daily_counts
  GROUP BY patientid, dateof
),
ranked AS (
  SELECT d.patientid, d.dateof, d.logged_food, d.cnt, t.total_cnt,
         ROUND(100.0 * d.cnt / t.total_cnt, 2) AS pct_of_day,
         RANK() OVER (
           PARTITION BY d.patientid, d.dateof
           ORDER BY d.cnt DESC, d.logged_food
         ) AS rnk
  FROM daily_counts d
  JOIN day_totals t
    ON t.patientid = d.patientid AND t.dateof = d.dateof
)
SELECT patientid, dateof, logged_food, cnt, pct_of_day
FROM ranked
WHERE rnk = 1
ORDER BY patientid, dateof;


/*11. Categorizes each glucose value into one of three glucose ranges:< 70:
"Hypoglycemia" (too low),70–180: */
WITH categorized AS (
    SELECT 
        patientid,
        dexcom_date,
        CASE 
            WHEN glucosevalue < 70 THEN 'Hypoglycemia'
            WHEN glucosevalue BETWEEN 70 AND 180 THEN 'Normal'
            ELSE 'Hyperglycemia'
        END AS glucose_category
    FROM dexcom
),
counts AS (
    SELECT 
        patientid,
        dexcom_date,
        glucose_category,
        COUNT(*) AS category_count
    FROM categorized
    GROUP BY patientid, dexcom_date, glucose_category
),
totals AS (
    SELECT 
        patientid,
        dexcom_date,
        SUM(category_count) AS total_count
    FROM counts
    GROUP BY patientid, dexcom_date
)
SELECT 
    c.patientid,
    c.dexcom_date,
    c.glucose_category,
    c.category_count,
    t.total_count,
    ROUND((c.category_count::numeric / t.total_count) * 100, 2) AS percentage
FROM counts c
JOIN totals t 
  ON c.patientid = t.patientid AND c.dexcom_date = t.dexcom_date
ORDER BY c.patientid, c.dexcom_date, c.glucose_category;
--------
/*12.Correlate Average Glucose and Average Heart Rate per Day */
WITH daily_glucose AS (
    SELECT 
        patientid,
        dexcom_date,
        AVG(glucosevalue) AS avg_glucose
    FROM dexcom
    GROUP BY patientid, dexcom_date
),
daily_hr AS (
    SELECT
        patientid,
        hr_date,
        AVG(heartrate) AS avg_heartrate
    FROM hr
    GROUP BY patientid, hr_date
)
SELECT
    g.patientid,
    g.dexcom_date AS date,
    g.avg_glucose,
    h.avg_heartrate
FROM daily_glucose g
JOIN daily_hr h
  ON g.patientid = h.patientid
 AND g.dexcom_date = h.hr_date
ORDER BY g.patientid, g.dexcom_date;
------
/*13.Count of HR Measurements Around Glucose Spikes */
- Step 1: Detect glucose spikes (>30 mg/dL from previous reading)
WITH glucose_spikes AS (
    SELECT 
        patientid,
        dexcom_date + dexcom_time::interval AS glucose_timestamp,
        glucosevalue,
        LAG(glucosevalue) OVER (
            PARTITION BY patientid
            ORDER BY dexcom_date, dexcom_time
        ) AS prev_glucose
    FROM dexcom
),

-- Step 2: Filter for significant spikes
filtered_glucose_spikes AS (
    SELECT *
    FROM glucose_spikes
    WHERE prev_glucose IS NOT NULL
      AND ABS(glucosevalue - prev_glucose) > 30
)

-- Step 3: Count HR records within 5 minutes *after* each glucose spike
SELECT
    g.patientid,
    g.glucose_timestamp,
    g.prev_glucose,
    g.glucosevalue,
    COUNT(h.heartrate) AS hr_measurements_within_5min
FROM filtered_glucose_spikes g
LEFT JOIN hr h
  ON g.patientid = h.patientid
 AND h.hr_date + h.hr_time::interval > g.glucose_timestamp
 AND h.hr_date + h.hr_time::interval <= g.glucose_timestamp + INTERVAL '5 minutes'
GROUP BY g.patientid, g.glucose_timestamp, g.prev_glucose, g.glucosevalue
ORDER BY g.patientid, g.glucose_timestamp;

/*14.create view Classify glucose levels into risk categories using Dexcom table */

CREATE OR REPLACE VIEW glucose_risk_classification AS
WITH daily_avg AS (
  SELECT
    patientid,
    dexcom_date,
    ROUND(AVG(glucosevalue), 1) AS avg_daily_glucose
  FROM dexcom
  WHERE glucosevalue IS NOT NULL
  GROUP BY patientid, dexcom_date
)
SELECT
  patientid,
  dexcom_date,
  avg_daily_glucose,
  CASE
    WHEN avg_daily_glucose < 140 THEN 'Low Risk'
    WHEN avg_daily_glucose < 180 THEN 'Moderate Risk'
    ELSE 'High Risk'
  END AS glucose_risk_category
FROM daily_avg;

—--- Test to run the view
SELECT * FROM glucose_risk_classification;


/* Question 15 How consistently does each patient log entries across days, 
and can we classify their behavioral reliability based on daily logging patterns?*/


WITH daily_logs AS (
  SELECT 
    patientid,
    dateof,
    COUNT(*) AS log_count
  FROM foodlog
  GROUP BY patientid, dateof
),

log_stats AS (
  SELECT 
    patientid,
    ROUND(AVG(log_count)::NUMERIC, 1) AS avg_logs_per_day,
    ROUND(STDDEV(log_count)::NUMERIC, 1) AS log_variability,
    COUNT(*) AS total_days_logged,
    CASE 
      WHEN STDDEV(log_count) < 1 THEN 'Highly Consistent'
      WHEN STDDEV(log_count) BETWEEN 1 AND 3 THEN 'Moderately Consistent'
      ELSE 'Inconsistent Logger'
    END AS consistency_tag
  FROM daily_logs
  GROUP BY patientid
)

SELECT * FROM log_stats
ORDER BY log_variability;

------------- End of Categery 3-----------------

 






 









