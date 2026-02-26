-- Start of Category 2 Intermediate Questions
-- Question 1: Identify patients showing the most consistent improvement or decline in daily HRV

WITH hrv AS (
  SELECT
    patientid, ibi_date,
    ROUND(STDDEV(ibi)::numeric, 6) AS daily_hrv
  FROM ibi
  GROUP BY patientid, ibi_date
)
SELECT
  patientid,
  ibi_date,
  daily_hrv,
  ROUND(daily_hrv - LAG(daily_hrv) OVER (PARTITION BY patientid ORDER BY ibi_date), 6) AS hrv_change,
  ROUND(AVG(daily_hrv) OVER (PARTITION BY patientid ORDER BY ibi_date ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 6) AS hrv_3day_avg,
  CASE
    WHEN daily_hrv > LAG(daily_hrv) OVER (PARTITION BY patientid ORDER BY ibi_date) THEN 'Improved'
    WHEN daily_hrv < LAG(daily_hrv) OVER (PARTITION BY patientid ORDER BY ibi_date) THEN 'Declined'
    ELSE 'Stable'
  END AS hrv_trend
FROM hrv
ORDER BY patientid, ibi_date;

-- Question 2 :  Classify patients’ daily average body temperatures into quartile-based bands.

WITH daily_temp AS (
    	SELECT patientid,
           temp_date,
           ROUND(AVG(temperature), 2) AS avg_temp,
           NTILE(4) OVER (ORDER BY ROUND(AVG(temperature), 2)) AS temp_quartile
    FROM temperature
    GROUP BY patientid, temp_date
)
SELECT *,
       CASE temp_quartile
           WHEN 4 THEN 'Very High'
           WHEN 3 THEN 'High'
           WHEN 2 THEN 'Moderate'
           ELSE 'Low'
       END AS temp_category
FROM daily_temp
ORDER BY patientid, temp_date;

/*Question3 : Cardio-Metabolic Risk Profiling:
Integrating Inter beat (Heart Rate Variability) and Glucose Control for Daily Patient Assessment*/

WITH day_stats AS (
 	 SELECT patientid,ibi_date, AVG(ibi) AS avg_ibi,
   	 STDDEV_SAMP(ibi) AS ibi_variability
  FROM ibi GROUP BY patientid, ibi_date),glucose_day AS (
  SELECT     patientid,     dexcom_date,     AVG(glucosevalue) AS avg_glucose
  FROM Dexcom   GROUP BY patientid, dexcom_date),percentiles AS (
  SELECT     PERCENTILE_CONT(0.33) WITHIN GROUP (ORDER BY ibi_variability) AS p33,
    PERCENTILE_CONT(0.66) WITHIN GROUP (ORDER BY ibi_variability) AS p66
  FROM day_stats )
SELECT   d.patientid, d.ibi_date,  ROUND(d.avg_ibi, 2) AS avg_ibi,
  ROUND(g.avg_glucose, 2) AS avg_glucose,
  ROUND(d.ibi_variability, 2) AS ibi_variability,
  CASE
    WHEN d.ibi_variability >= p.p66 THEN 'High - Healthy Rhythm'
    WHEN d.ibi_variability >= p.p33 THEN 'Moderate - Normal Rhythm'
    	ELSE 'Low - Possible Stress'
 	 END AS ibi_category,
  	CASE 
    	WHEN g.avg_glucose >= 180 THEN 'High Glucose'
    	WHEN g.avg_glucose >= 140 THEN 'Moderate Glucose'
    	ELSE 'Normal Glucose'
 	 END AS glucose_category,
  CASE 
    WHEN d.ibi_variability < p.p33 THEN
      CASE 
        WHEN g.avg_glucose >= 180 THEN 'High Risk - Low HRV & High Glucose'
        WHEN g.avg_glucose >= 140 THEN 'Elevated Risk - Low HRV & Moderate Glucose'
        ELSE 'Moderate Risk - Low HRV & Normal Glucose'
      END
    WHEN d.ibi_variability < p.p66 THEN
      CASE 
        WHEN g.avg_glucose >= 180 THEN 'Elevated Risk - Moderate HRV & High Glucose'
        WHEN g.avg_glucose >= 140 THEN 'Moderate Risk - Moderate HRV & Moderate Glucose'
        ELSE 'Low Risk - Moderate HRV & Normal Glucose'
      END
   	 ELSE -- ibi_variability >= p66
      	CASE 
        	WHEN g.avg_glucose >= 180 THEN 'Elevated Risk - High HRV & High Glucose'
       	 WHEN g.avg_glucose >= 140 THEN 'Low Risk - High HRV & Moderate Glucose'
        	ELSE 'Low Risk - High HRV & Normal Glucose'
      	END
  	END AS cardio_metabolic_risk_status
FROM day_stats d
CROSS JOIN percentiles p  -- Explicit CROSS JOIN (clearer intent)
LEFT JOIN glucose_day g ON d.patientid = g.patientid AND d.ibi_date = g.dexcom_date
ORDER BY d.patientid, d.ibi_date;


---Question 4: Analyze the relationship between daily nutrient intake and average glucose levels
WITH daily_data AS (
  	  SELECT
        n.patientid, n.dateof::date AS log_date,
        ROUND(SUM(n.total_fat)::numeric, 2) AS total_fat,
        ROUND(SUM(n.dietary_fiber)::numeric, 2) AS total_fiber,
        ROUND(SUM(n.sugar)::numeric, 2) AS total_sugar,
        ROUND(SUM(n.total_carb)::numeric, 2) AS total_carbs,
        ROUND(SUM(n.protein)::numeric, 2) AS total_protein,
        ROUND(SUM(n.calorie)::numeric, 2) AS total_calories,
        ROUND(AVG(g.glucosevalue)::numeric, 2) AS avg_glucose
    FROM foodlog n
    INNER JOIN dexcom g ON n.patientid = g.patientid
        AND n.dateof::date = g.dexcom_date::date
    GROUP BY n.patientid, n.dateof::date
),
correlations AS (
    SELECT
        patientid,
        ROUND(corr(total_sugar, avg_glucose)::numeric, 3) AS corr_sugar_glucose,
        ROUND(corr(total_carbs, avg_glucose)::numeric, 3) AS corr_carbs_glucose,
        ROUND(corr(total_fiber, avg_glucose)::numeric, 3) AS corr_fiber_glucose,
        ROUND(corr(total_fat, avg_glucose)::numeric, 3) AS corr_fat_glucose,
        ROUND(corr(total_protein, avg_glucose)::numeric, 3) AS corr_protein_glucose,
        ROUND(corr(total_calories, avg_glucose)::numeric, 3) AS corr_calories_glucose
    FROM daily_data
    GROUP BY patientid
)
SELECT
    patientid, corr_sugar_glucose, corr_carbs_glucose,
	corr_fiber_glucose, corr_fat_glucose, corr_protein_glucose,
    corr_calories_glucose,
    CASE 
        WHEN corr_sugar_glucose >= 0.7 THEN 'Strong Positive (Sugar-sensitive)'
        WHEN corr_sugar_glucose >= 0.3 THEN 'Moderate Positive'
        WHEN corr_sugar_glucose > -0.3 THEN 'Weak/No Correlation'
        WHEN corr_sugar_glucose > -0.7 THEN 'Moderate Negative'
        ELSE 'Strong Negative'
    END AS sugar_glucose_status,
    CASE 
        WHEN corr_carbs_glucose >= 0.7 THEN 'Strong Positive'
        WHEN corr_carbs_glucose >= 0.3 THEN 'Moderate Positive'
        WHEN corr_carbs_glucose > -0.3 THEN 'Weak/No Correlation'
        WHEN corr_carbs_glucose > -0.7 THEN 'Moderate Negative'
        ELSE 'Strong Negative'
    END AS carbs_glucose_status,
    CASE 
        WHEN corr_fiber_glucose >= 0.7 THEN 'Strong Positive'
        WHEN corr_fiber_glucose >= 0.3 THEN 'Moderate Positive'
        WHEN corr_fiber_glucose > -0.3 THEN 'Weak/No Correlation'
        WHEN corr_fiber_glucose > -0.7 THEN 'Moderate Negative'
        ELSE 'Strong Negative'
    END AS fiber_glucose_status,
    CASE 
        WHEN corr_fat_glucose >= 0.7 THEN 'Strong Positive'
        WHEN corr_fat_glucose >= 0.3 THEN 'Moderate Positive'
        WHEN corr_fat_glucose > -0.3 THEN 'Weak/No Correlation'
        WHEN corr_fat_glucose > -0.7 THEN 'Moderate Negative'
        ELSE 'Strong Negative'
    END AS fat_glucose_status,
    CASE 
        WHEN corr_protein_glucose >= 0.7 THEN 'Strong Positive'
        WHEN corr_protein_glucose >= 0.3 THEN 'Moderate Positive'
        WHEN corr_protein_glucose > -0.3 THEN 'Weak/No Correlation'
        WHEN corr_protein_glucose > -0.7 THEN 'Moderate Negative'
        ELSE 'Strong Negative'
    END AS protein_glucose_status
FROM correlations
ORDER BY patientid;

/*Question 5:  For each patient, analyze heart rate data to compute bottom 5% and top 5% percentile statistics,
along with overall averages and standard deviation, to identify extreme and typical heart rate patterns.*/

WITH hr_percentiles AS (
   	SELECT   patientid,   heartrate,
        PERCENT_RANK() OVER (PARTITION BY patientid ORDER BY hr) AS percentile_rank
    FROM hr)
SELECT
    patientid,
    
    -- Bottom 5% Statistics
    COUNT(*) FILTER (WHERE percentile_rank <= 0.05) AS bottom_5_count,
    MIN(heartrate) FILTER (WHERE percentile_rank <= 0.05) AS min_hr_bottom_5,
    ROUND(AVG(heartrate) FILTER (WHERE percentile_rank <= 0.05)::numeric, 2) AS avg_hr_bottom_5,
    MAX(heartrate) FILTER (WHERE percentile_rank <= 0.05) AS max_hr_bottom_5,
    
    -- Top 5% Statistics
    COUNT(*) FILTER (WHERE percentile_rank >= 0.95) AS top_5_count,
    MIN(heartrate) FILTER (WHERE percentile_rank >= 0.95) AS min_hr_top_5,
    ROUND(AVG(heartrate) FILTER (WHERE percentile_rank >= 0.95)::numeric, 2) AS avg_hr_top_5,
    MAX(heartrate) FILTER (WHERE percentile_rank >= 0.95) AS max_hr_top_5,
    
    -- Overall Statistics
    COUNT(*) AS total_readings,
    ROUND(AVG(heartrate)::numeric, 2) AS overall_avg_hr,
    ROUND(STDDEV(heartrate)::numeric, 2) AS hr_std_dev

FROM hr_percentiles GROUP BY patientid ORDER BY patientid;

/*Question 6: How can we summarize and evaluate each patient’s daily temperature 
and heart rate to identify unusually high values and rank them?
*/

WITH daily_temp AS (
    -- Aggregate daily temperature per patient
    SELECT
        patientid, temp_date AS log_date,
        AVG(temperature) AS avg_temp
    FROM temperature
    GROUP BY patientid, temp_date
),
daily_hr AS (
    -- Aggregate daily heart rate per patient
    SELECT
        patientid, hr_date AS log_date,
        AVG(heartrate) AS avg_hr
    FROM hr    GROUP BY patientid, hr_date
),daily_metrics AS (
    -- Join aggregated temp and HR
    SELECT
        t.patientid,    t.log_date,
        ROUND(t.avg_temp,2) AS avg_temp,
        ROUND(h.avg_hr,2) AS avg_hr
    FROM daily_temp t    JOIN daily_hr h
      ON t.patientid = h.patientid
     AND t.log_date = h.log_date
),
patient_stats AS (
    -- Compute mean and standard deviation per patient
    SELECT
        patientid,
        AVG(avg_temp) AS mean_temp,
        STDDEV(avg_temp) AS sd_temp,
        AVG(avg_hr) AS mean_hr,
        STDDEV(avg_hr) AS sd_hr
    FROM daily_metrics
    GROUP BY patientid
),
ranked_metrics AS (
    -- Add ranking per patient for temp and HR
    SELECT
        d.*,
        RANK() OVER (PARTITION BY patientid ORDER BY avg_temp DESC) AS temp_rank,
        RANK() OVER (PARTITION BY patientid ORDER BY avg_hr DESC) AS hr_rank
    FROM daily_metrics d
)
SELECT
    r.patientid,    r.log_date,
    r.avg_temp AS avg_temperature,
    r.avg_hr AS avg_heartrate,
    ROUND(s.mean_temp,2) AS mean_temp,
    ROUND(s.sd_temp,2) AS std_dev_temp,
    ROUND(s.mean_hr,2) AS mean_hr,
    ROUND(s.sd_hr,2) AS std_dev_hr,
    r.temp_rank,    r.hr_rank,
    CASE WHEN r.avg_temp > s.mean_temp THEN 'Above Avg' ELSE 'Normal' END AS temp_status,
    CASE WHEN r.avg_hr > s.mean_hr THEN 'Above Avg' ELSE 'Normal' END AS hr_status
FROM ranked_metrics r
JOIN patient_stats s
  ON r.patientid = s.patientid
ORDER BY r.patientid, r.log_date;

/*Question 7.Classify participants into glucose risk categories
based on their average daily glucose levels using PostgreSQL window functions. */

WITH daily_avg AS (
  SELECT
    patientid,
    dexcom_date,
    AVG(glucosevalue) AS avg_daily_glucose
  FROM dexcom
  GROUP BY patientid, dexcom_date
),
classified AS (
  SELECT
    patientid,
    dexcom_date,
    CASE
      WHEN AVG(glucosevalue) < 140 THEN 'Low Risk'
      WHEN AVG(glucosevalue) < 180 THEN 'Moderate Risk'
      ELSE 'High Risk'
    END AS glucose_risk_category
  FROM dexcom
  GROUP BY patientid, dexcom_date
)
SELECT
  patientid,
  glucose_risk_category,
  COUNT(*) AS days_in_category
FROM classified
GROUP BY patientid, glucose_risk_category
ORDER BY patientid, glucose_risk_category;

/*Question 8.Calculate the average number of calories consumed per day by patients whose
heart rate exceeded 100 beats per minute in at least 15% of their daytime readings*/
WITH hr_stats AS (
  SELECT
    patientid,
    COUNT(*) FILTER (WHERE EXTRACT(HOUR FROM hr_time) BETWEEN 9 AND 18) AS total_daytime_hr,
    COUNT(*) FILTER (
      WHERE EXTRACT(HOUR FROM hr_time) BETWEEN 9 AND 18 AND heartrate > 100
    ) AS high_hr_count
  FROM hr
  WHERE heartrate IS NOT NULL
  GROUP BY patientid
),
eligible_patients AS (
  SELECT
    patientid,
    ROUND(high_hr_count * 100.0 / total_daytime_hr, 2) AS heart_rate_spike_percentage
  FROM hr_stats
  WHERE high_hr_count * 1.0 / total_daytime_hr >= 0.15
),
daily_calories AS (
  SELECT
    patientid,
    dateof ,
    SUM(calorie) AS total_daily_calories
  FROM foodlog
  WHERE calorie IS NOT NULL
    AND patientid IN (SELECT patientid FROM eligible_patients)
  GROUP BY patientid, dateof
),
avg_daily_calories AS (
  SELECT
    patientid,
    ROUND(AVG(total_daily_calories), 1) AS avg_daily_calories
  FROM daily_calories
  GROUP BY patientid
)

SELECT
  a.patientid,
  a.avg_daily_calories,
  e.heart_rate_spike_percentage
FROM avg_daily_calories a
JOIN eligible_patients e ON a.patientid = e.patientid
ORDER BY a.patientid;

/*Question 9.Detect heart rate spike using average of prior 10 readings for the patients , 
publish only the heart rate spike records and identify how many hours per day the patient has spikes*/

WITH hr_with_avg AS (
  SELECT
    patientid,
    hr_date,
	hr_time,
    heartrate,
    AVG(heartrate) OVER (
      PARTITION BY patientid
      ORDER BY hr_date,hr_time
      ROWS BETWEEN 10 PRECEDING AND 1 PRECEDING
    ) AS avg_prev_10
  FROM hr
),
spikes_only AS (
  SELECT
    patientid,
	hr_date,
    hr_time,
    heartrate,
    avg_prev_10
  FROM hr_with_avg
  WHERE heartrate > avg_prev_10
),
hourly_spike_summary AS (
  SELECT
    patientid,
    hr_date,
    EXTRACT(HOUR FROM hr_time) AS hr_hour,
    COUNT(*) AS spike_count
  FROM spikes_only
  GROUP BY patientid, hr_date, EXTRACT(HOUR FROM hr_time)
),
daily_spike_hours AS (
  SELECT
    patientid,
    hr_date,
    COUNT(DISTINCT hr_hour) AS spike_hours_per_day
  FROM hourly_spike_summary
  GROUP BY patientid, hr_date
)
SELECT *
FROM daily_spike_hours
ORDER BY patientid, hr_date;

--Question10.Detect average body temparature for patients during morning, evening and night times.

WITH classified_temp AS (
  SELECT
    patientid,
    temperature,
    temp_date,
    CASE
      WHEN EXTRACT(HOUR FROM temp_time) BETWEEN 5 AND 11 THEN 'Morning'
      WHEN EXTRACT(HOUR FROM temp_time) BETWEEN 12 AND 16 THEN 'Afternoon'
      WHEN EXTRACT(HOUR FROM temp_time) BETWEEN 17 AND 20 THEN 'Evening'
      WHEN EXTRACT(HOUR FROM temp_time) >= 21 OR EXTRACT(HOUR FROM temp_time) < 5 THEN 'Night'
      ELSE 'Other'
    END AS time_of_day
  FROM temperature
),
master AS (
  SELECT
    patientid,
    COALESCE(ROUND(AVG(temperature) FILTER (WHERE time_of_day = 'Morning'), 2)::TEXT, 'No data available') AS morning_avg,
    COALESCE(ROUND(AVG(temperature) FILTER (WHERE time_of_day = 'Afternoon'), 2)::TEXT, 'No data available') AS afternoon_avg,
    COALESCE(ROUND(AVG(temperature) FILTER (WHERE time_of_day = 'Evening'), 2)::TEXT, 'No data available') AS evening_avg,
    COALESCE(ROUND(AVG(temperature) FILTER (WHERE time_of_day = 'Night'), 2)::TEXT, 'No data available') AS night_avg
  FROM classified_temp
  GROUP BY patientid
)
SELECT *
FROM master
ORDER BY patientid;

--Question 11.Identify night time stability vs fluctuations in IBI
WITH classified_ibi AS (
  SELECT
    patientid,
	ibi_date,
    ibi_time,
    ibi,
    CASE
      WHEN EXTRACT(HOUR FROM ibi_time) >= 21 OR EXTRACT(HOUR FROM ibi_time) < 5 THEN 'Night'
      ELSE 'Other'
    END AS time_of_day
  FROM ibi
),
night_ibi AS (
  SELECT *
  FROM classified_ibi
  WHERE time_of_day = 'Night'
),
night_stats AS (
  SELECT
    patientid,
    ibi_date,
    COUNT(*) AS readings,
    AVG(ibi) AS avg_ibi,
    STDDEV(ibi) AS ibi_stddev,
    MAX(ibi) - MIN(ibi) AS ibi_range,
    CASE
      WHEN STDDEV(ibi) < 50 THEN 'Stable'
      WHEN STDDEV(ibi) >= 50 THEN 'Fluctuating'
      ELSE 'Unknown'
    END AS ibi_stability
  FROM night_ibi
  GROUP BY patientid, ibi_date
)

SELECT *
FROM night_stats
ORDER BY patientid, ibi_date;

--Question 12:HR Trend during active hours and rest hours.
WITH hr_classified AS (
  SELECT
    patientid,
    hr_date,
    heartrate,
    CASE
      WHEN EXTRACT(HOUR FROM hr_time) BETWEEN 6 AND 21 THEN 'Active'
      ELSE 'Rest'
    END AS hr_period
  FROM hr
  WHERE heartrate IS NOT NULL
),
hr_trend AS (
  SELECT
    patientid,
    hr_date,
    hr_period,
    ROUND(AVG(heartrate), 1) AS avg_hr
  FROM hr_classified
  GROUP BY patientid, hr_date, hr_period
)
SELECT *
FROM hr_trend
ORDER BY patientid, hr_date, hr_period;

-- Question 13: Compare current and two previous glucose level for any particular patient 
--to check the trend in glucose level

SELECT
  patientid,
  dexcom_date || '  ' || dexcom_time AS Time_of_observation,
  glucosevalue AS current_glucose,

  -- Previous glucose with 'NA' if NULL
  CASE
    WHEN LAG(glucosevalue) OVER (
      PARTITION BY patientid
      ORDER BY dexcom_date, dexcom_time
    ) IS NULL THEN 'NA'
    ELSE LAG(glucosevalue) OVER (
      PARTITION BY patientid
      ORDER BY dexcom_date, dexcom_time
    )::TEXT
  END AS previous_glucose,

  -- Second last glucose with 'NA' if NULL
  CASE
    WHEN LAG(glucosevalue, 2) OVER (
      PARTITION BY patientid
      ORDER BY dexcom_date, dexcom_time
    ) IS NULL THEN 'NA'
    ELSE LAG(glucosevalue, 2) OVER (
      PARTITION BY patientid
      ORDER BY dexcom_date, dexcom_time
    )::TEXT
  END AS second_last_glucose

FROM dexcom
WHERE patientid = 3;

-- Question 14: Check if change in glucose level has any significant impact on heartrate
WITH hr_dedup AS (
  SELECT DISTINCT ON (patientid, hr_date, hr_time)
    patientid,
    hr_date,
    hr_time,
    heartrate
  FROM hr
  ORDER BY patientid, hr_date, hr_time, heartrate
)

-- Step 2: Join with dexcom and compute deltas
SELECT
  d.patientid,
  d.dexcom_date || ' ' || d.dexcom_time AS time_of_observation,
  d.glucosevalue AS current_glucose,
  

  -- Previous glucose value
  LAG(d.glucosevalue) OVER (
    PARTITION BY d.patientid
    ORDER BY d.dexcom_date, d.dexcom_time
  ) AS previous_glucose,
h.heartrate AS current_heartrate,
  -- Previous heart rate value
  LAG(h.heartrate) OVER (
    PARTITION BY d.patientid
    ORDER BY d.dexcom_date, d.dexcom_time
  ) AS previous_heartrate,

  -- Deltas
  d.glucosevalue - LAG(d.glucosevalue) OVER (
    PARTITION BY d.patientid
    ORDER BY d.dexcom_date, d.dexcom_time
	
  ) AS glucose_delta,
   
  h.heartrate - LAG(h.heartrate) OVER (
    PARTITION BY d.patientid
    ORDER BY d.dexcom_date, d.dexcom_time
  ) AS heartrate_delta

FROM dexcom d
JOIN hr_dedup h
  ON d.patientid = h.patientid
  AND d.dexcom_date = h.hr_date
  AND d.dexcom_time = h.hr_time;

-- Question 15: Analyze how glucose levels fluctuate hour by hour.

SELECT
  patientid,
  DATE_TRUNC('hour', TO_TIMESTAMP(dexcom_date || ' ' || dexcom_time, 'YYYY-MM-DD HH24:MI:SS')) AS hour_block,
  AVG(glucosevalue) AS avg_glucose
FROM dexcom
GROUP BY patientid, hour_block
ORDER BY hour_block;

-- Question 16: calculate the average of glucose for a patient in the interval of three hours  gap

SELECT
  patientid,

    DATE_TRUNC('day', TO_TIMESTAMP(dexcom_date || ' ' || dexcom_time, 'YYYY-MM-DD HH24:MI:SS')) +
  INTERVAL '3 hours' * FLOOR(EXTRACT(HOUR FROM TO_TIMESTAMP(dexcom_date || ' ' || dexcom_time, 'YYYY-MM-DD HH24:MI:SS')) / 3) AS three_hour_block,

  AVG(glucosevalue) AS avg_glucose
FROM dexcom  where patientid = 3
GROUP BY patientid, three_hour_block
ORDER BY patientid, three_hour_block;

---Question 17: Identify top 3 meals that cause the highest average glucose spike per patient (post-meal within 2 hours).

WITH glucose_after_meal AS (
    SELECT
        f.patientid,
        f.dateof,
        f.time_start,
        f.logged_food,
        AVG(d.glucosevalue) AS avg_glucose_after
    FROM dexcom d
    JOIN foodlog f
        ON d.patientid = f.patientid
       AND d.dexcom_date = f.dateof
       AND d.dexcom_time BETWEEN f.time_start AND (f.time_start + INTERVAL '2 hour')
    GROUP BY f.patientid, f.dateof, f.time_start, f.logged_food
),
ranked_foods AS (
    SELECT
        patientid,
        logged_food,
        avg_glucose_after,
        RANK() OVER (PARTITION BY patientid ORDER BY avg_glucose_after DESC) AS glucose_rank
    FROM glucose_after_meal
)
SELECT * FROM ranked_foods WHERE glucose_rank <= 3;

---Question 18: Combined Health Risk Index to generate a composite health score combining HbA1c, 
--glucose variability, heart rate, and EDA

WITH glucose_var AS (
    SELECT patientid, STDDEV(glucosevalue) AS glucose_std
    FROM dexcom GROUP BY patientid
),
hr_avg AS (
    SELECT patientid, AVG(heartrate) AS avg_hr
    FROM hr GROUP BY patientid
),
eda_avg AS (
    SELECT patientid, AVG(eda) AS avg_eda
    FROM eda GROUP BY patientid
)
SELECT
    dem.patientid,
    dem.hba1c,
    g.glucose_std,
    h.avg_hr,
    e.avg_eda,
    ROUND((dem.hba1c*0.4 + g.glucose_std*0.3 + h.avg_hr*0.2 + e.avg_eda*0.1), 2) AS health_risk_index,
    RANK() OVER (ORDER BY (dem.hba1c*0.4 + g.glucose_std*0.3 + h.avg_hr*0.2 + e.avg_eda*0.1) DESC) AS risk_rank
FROM demography dem
JOIN glucose_var g ON dem.patientid = g.patientid
JOIN hr_avg h ON dem.patientid = h.patientid
JOIN eda_avg e ON dem.patientid = e.patientid;

--Question 19.	Daily quality check: readings per day & median EDA
SELECT patientid, eda_date,
       COUNT(*) AS readings_per_day,
       PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY eda) AS median_eda
FROM eda
GROUP BY patientid, eda_date
ORDER BY readings_per_day DESC;


-- Question 20. Day vs Night EDA by patient

SELECT patientid,
       round(AVG(CASE WHEN eda_time BETWEEN '06:00:00' AND '18:00:00' THEN eda END),3) AS avg_eda_day_time,
   round(AVG(CASE WHEN eda_time NOT BETWEEN '06:00:00' AND '18:00:00' THEN eda END),3) AS avg_eda_night_time
FROM eda
GROUP BY patientid;

-- Question 21 


SELECT patientid,
       AVG( (EXTRACT(DOW FROM dateof)::int IN (0,6))::int ) AS weekend_share
FROM foodlog
GROUP BY patientid
ORDER BY weekend_share DESC;

----- Question 22  Find how many food log entries each patient has per day, and
--show only those who logged more than 3 items in a day

WITH daily_logs AS (
    SELECT 
        patientid,
        dateof,
        COUNT(*) AS foodlogs_per_day
    FROM foodlog
    GROUP BY patientid, dateof
)
SELECT *
FROM daily_logs
WHERE foodlogs_per_day > 3
ORDER BY foodlogs_per_day DESC;

--Question 23: Find each patient’s gender and the average daily heart rate across all days

SELECT d.patientid,
     d.gender,
       round(AVG(h.heartrate),2) AS avg_daily_heartrate
FROM demography d
JOIN hr h
  ON d.patientid = h.patientid
GROUP BY d.patientid, d.gender
ORDER BY avg_daily_heartrate DESC;

--Question 24 : Detect rapid spikes (e.g., difference > 30 mg/dL between two readings)
SELECT *
FROM (
    SELECT 
        patientid,
        dexcom_date,
        dexcom_time,
        indexval,
        glucosevalue,
        LAG(glucosevalue) OVER (
            PARTITION BY patientid, dexcom_date
            ORDER BY indexval
        ) AS previous_value,
        (glucosevalue - LAG(glucosevalue) OVER (
            PARTITION BY patientid, dexcom_date
            ORDER BY indexval
        )) AS difference
    FROM 
        dexcom  --  Replace with your actual table name
    WHERE 
        patientid = 1
) sub
WHERE 
    ABS(difference) > 30
ORDER BY 
    dexcom_date, indexval;

-- Question 25: Daily Count of Hypo/Hyperglycemic Events

SELECT 
    patientid,dexcom_date,
    COUNT(CASE WHEN glucosevalue < 70 THEN 1 END) AS hypo_count,
    COUNT(CASE WHEN glucosevalue > 180 THEN 1 END) AS hyper_count
FROM dexcom
GROUP BY patientid,dexcom_date
ORDER BY patientid,dexcom_date;

-- Question 26: Categorizes each glucosevalue into one of three 
--glucose ranges:< 70: "Hypoglycemia" (too low),70–180: "Normal" (target range),

WITH categorized AS (
    SELECT 
        CASE 
            WHEN glucosevalue < 70 THEN 'Hypoglycemia'
            WHEN glucosevalue BETWEEN 70 AND 180 THEN 'Normal'
            ELSE 'Hyperglycemia'
        END AS glucose_category
    FROM dexcom
)
SELECT glucose_category, COUNT(*) AS reading_count
FROM categorized
GROUP BY glucose_category;

/* Question 27 Rolling average of heart rate over the last 5 readings using the AVG () 
window function with a ROWS frame clause */

SELECT 
    patientid,
    hr_date,
    hr_time,
    heartrate,
    ROUND(
        AVG(heartrate) OVER (
            PARTITION BY patientid
            ORDER BY hr_date, hr_time
            ROWS BETWEEN 4 PRECEDING AND CURRENT ROW
        ), 2
    ) AS rolling_avg_5
FROM hr;  


--Question 28 -- What are the first and last glucose readings recorded for each patient on each day, 
--and how can we use ranking logic to track daily glucose coverage and trends?

WITH ranked_readings AS (
  SELECT 
    patientid,
    dexcom_date,
    dexcom_time,
    glucosevalue,
    ROW_NUMBER() OVER (PARTITION BY patientid, dexcom_date ORDER BY dexcom_time ASC) AS rn_asc,
    ROW_NUMBER() OVER (PARTITION BY patientid, dexcom_date ORDER BY dexcom_time DESC) AS rn_desc
  FROM dexcom
)

SELECT 
  patientid,
  dexcom_date,
  MAX(CASE WHEN rn_asc = 1 THEN dexcom_time END) AS first_reading_time,
  MAX(CASE WHEN rn_asc = 1 THEN glucosevalue END) AS first_glucose,
  MAX(CASE WHEN rn_desc = 1 THEN dexcom_time END) AS last_reading_time,
  MAX(CASE WHEN rn_desc = 1 THEN glucosevalue END) AS last_glucose
FROM ranked_readings
GROUP BY patientid, dexcom_date
ORDER BY patientid, dexcom_date;

-- Question 29 Rolling average of heart rate over the last 5 readings using the AVG () window function with a ROWS frame clause

WITH ordered_hr AS (
  SELECT 
    patientid,
    hr_date,
    heartrate,
    ROW_NUMBER() OVER (
      PARTITION BY patientid 
      ORDER BY hr_date
    ) AS rn
  FROM hr
)

SELECT 
  patientid,
  hr_date,
  heartrate,
  ROUND(
    AVG(heartrate) OVER (
      PARTITION BY patientid 
      ORDER BY rn 
      ROWS BETWEEN 4 PRECEDING AND CURRENT ROW
    ), 1
  ) AS rolling_avg_hr_5
FROM ordered_hr
ORDER BY patientid, rn;

-- Question 30 

WITH daily_device_counts AS (
  SELECT 
    patientid,
    dexcom_date,
    sourcedeviceid,
    COUNT(*) AS daily_readings
  FROM dexcom
  GROUP BY patientid, dexcom_date, sourcedeviceid
),

device_summary AS (
  SELECT 
    sourcedeviceid,
    COUNT(DISTINCT patientid) AS patient_count,
    COUNT(*) AS total_days_reported,
    SUM(daily_readings) AS total_readings,
    ROUND(AVG(daily_readings), 1) AS avg_readings_per_day,
    RANK() OVER (ORDER BY SUM(daily_readings) DESC) AS usage_rank
  FROM daily_device_counts
  GROUP BY sourcedeviceid
)

SELECT * FROM device_summary
ORDER BY usage_rank;

--- ******** End Of category 2 Intermedite Questions ***********----------



