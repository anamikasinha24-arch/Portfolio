-- Category 1 Simple Select Querries 

/* Q1. Which patients triggered biometric alerts based on abnormal heart rate,
interbeat interval, electrodermal activity, or glucose levels? */

SELECT	PATIENTID, 	'High HR' AS ALERT_TYPE
FROM HR WHERE	HEARTRATE > 120
UNION
SELECT 	PATIENTID,	'Low IBI' AS ALERT_TYPE
FROM IBI WHERE 	IBI < 500
UNION
SELECT 	PATIENTID,	'High EDA' AS ALERT_TYPE
FROM EDA WHERE 	EDA > 0.7
UNION
SELECT 	PATIENTID,	'High Glucose' AS ALERT_TYPE
FROM DEXCOM WHERE 	GLUCOSEVALUE > 180;

-- Q2.Which patients have consistently high heart rate and low IBI?

SELECT hr.patientid,
ROUND(AVG(hr.heartrate), 1) AS avg_hr,
ROUND(AVG(ibi.ibi), 2) AS avg_ibi,
CASE
	WHEN AVG(hr.heartrate) > 100 AND AVG(ibi.ibi) < 600 THEN
	'High Stress'
	ELSE 'Normal'
END AS stress_flag
FROM hr
JOIN ibi ON hr.patientid = ibi.patientid AND hr.hr_time =
ibi.ibi_time 
GROUP BY hr.patientid;

/* Q 3.Find the average and peak glucose levels for each patient, grouped by time of
day (Morning, Afternoon, Evening, Night).
*/
SELECT patientid,
CASE
	WHEN EXTRACT(HOUR FROM dexcom_time) BETWEEN 5 AND 11 THEN 'Morning'
	WHEN EXTRACT(HOUR FROM dexcom_time) BETWEEN 12 AND 17 THEN 'Afternoon'
	WHEN EXTRACT(HOUR FROM dexcom_time) BETWEEN 18 AND 22 THEN 'Evening'
	ELSE 'Night'
END AS time_of_day,
ROUND(AVG(glucosevalue), 2) AS avg_glucose,
MAX(glucosevalue) AS peak_glucose
FROM dexcom
WHERE glucosevalue IS NOT NULL
GROUP BY patientid, time_of_day
ORDER BY avg_glucose DESC;

/* Q4. Classify patient based on hba1c and find the count of patients based on gender and
range of hb1ac*/

SELECT  gender ,
 CASE
	 WHEN HbA1c >= 6.5 THEN 'Diabetic'
	 WHEN HbA1c BETWEEN 5.7 AND 6.4 THEN 'Pre-diabetic'
	 ELSE 'Normal'
 END AS classification,
 COUNT(*) AS patient_count
FROM Demography
WHERE HbA1c IS NOT NULL AND gender IS NOT NULL
GROUP BY gender, classification
ORDER BY classification, gender;

-- Question.5 Number of meal count per day for individual patient

SELECT 
    patientid,
    dateof AS meal_date,
    COUNT(*) AS meals
FROM foodlog
GROUP BY patientid, dateof
ORDER BY patientid, meal_date;

-- Question 6:  Calculate for each patient Range of body temp as min as max on daily basis
select patientid, temp_date as date, min(temperature.temperature) as min_temp,
	max(temperature.temperature) as max_temp
from temperature group by temp_date, patientid order by patientid,date;


--Question 7:  Checking what is the Average Heart rate for male and female

SELECT dem.gender, AVG(hr.heartrate) AS avg_hr
FROM demography dem
JOIN hr  ON dem.patientid = hr.patientid
GROUP BY dem.gender;

-- Question 8: Classifying the category of each patient based on their minimum and maximum glucose level
SELECT patientid,
       MIN(glucosevalue) AS min_glucose,
       MAX(glucosevalue) AS max_glucose,
       CASE
         WHEN MIN(glucosevalue) < 70 THEN 'Low'
         WHEN MAX(glucosevalue) BETWEEN 70 AND 140 THEN 'Normal'
         WHEN MAX(glucosevalue) BETWEEN 141 AND 180 THEN 'Elevated'
         ELSE 'High'
       END AS glucose_category
FROM dexcom
GROUP BY patientid
order by glucose_category ;

--Question 9: Display the top 5 patients with the highest HbA1c levels, and what is their gender

SELECT *
FROM demography
ORDER BY hba1c DESC
LIMIT 5;

-- Question10 : Group the patients by gender and calculate the Average HbA1c for each group.

SELECT gender, COUNT(*) AS total
FROM demography GROUP BY gender;

-- Question 11.Patients with high HbA1c (≥ 5.5)
SELECT patientid, gender, hba1c
FROM demography
WHERE hba1c >= 5.5
ORDER BY hba1c DESC;

-- Question 12. Average Heart Rate per Day

 SELECT patientid, hr_date, 
       ROUND(AVG(heartrate),2) AS avg_heartrate
FROM hr
GROUP BY patientid, hr_date
ORDER BY patientid, hr_date;


--13. Minimum and Maximum Heart Rate per Patient 
SELECT patientid, 
       MIN(heartrate) AS min_hr, 
       MAX(heartrate) AS max_hr
FROM hr
GROUP BY patientid;

/* Question 14. Which patients consistently record skin temperature below 30°C, 
and how frequently does this occur across genders?.*/
SELECT 
  t.patientid,
  d.gender,
  COUNT(*) AS low_temp_count
FROM temperature t
JOIN demography d ON t.patientid = d.patientid
WHERE t.temperature < 30
GROUP BY t.patientid, d.gender
HAVING COUNT(*) > 10
ORDER BY low_temp_count DESC;

--Question 15: Find the daily glucose pattern for patients with high HbA1c and categorize each day as low, normal,
--or high.
SELECT 
  d.patientid,
  dx.date_rec as date_recorded,
  ROUND(AVG(dx.glucosevalue), 2) AS daily_avg_glucose,
  CASE
    WHEN AVG(dx.glucosevalue) < 70 THEN 'Low'
    WHEN AVG(dx.glucosevalue) BETWEEN 70 AND 180 THEN 'Normal'
    WHEN AVG(dx.glucosevalue) > 180 THEN 'High'
    ELSE 'Unknown'
  END AS glycemic_status
FROM demography d
JOIN dexcom dx ON d.patientid = dx.patientid
WHERE d.hba1c > 5.7
GROUP BY d.patientid, dx.date_rec
ORDER BY d.patientid, dx.date_rec;

--Question 16: How do daily carbohydrate and sugar intake affect average glucose levels?
SELECT 
  f.patientid,
  f.dateof AS log_date,
  ROUND(AVG(f.total_carb), 2) AS avg_carb_intake,
  ROUND(AVG(f.sugar), 2) AS avg_sugar,
  ROUND(AVG(d.glucosevalue), 2) AS avg_glucose
FROM foodlog f
JOIN dexcom d 
  ON f.patientid = d.patientid 
  AND f.dateof = d.date_rec
GROUP BY f.patientid, f.dateof
ORDER BY f.patientid, f.dateof;

--Question 17: What are the daily average, variability, and stress/activity interpretation of EDA readings for each patient?

SELECT 
    patientid,
    date_rec AS eda_date,
    round(AVG(eda),2) AS eda_daily_avg,
    round(STDDEV(eda),2) AS eda_daily_variability,
    CASE 
        WHEN STDDEV(eda) < 0.1 THEN 'Stable / Calm'
        WHEN STDDEV(eda) < 0.3 THEN 'Moderate fluctuations'
        ELSE 'High variability ( stress/exercise)'
    END AS interpretation
FROM eda
GROUP BY patientid, date_rec
ORDER BY patientid, date_rec;

-- Question 18: How can we categorize each patient’s daily calorie and protein intake?
SELECT patientid, dateof,
       SUM(calorie) AS total_calories,  SUM(protein) AS total_protein,
       CASE 
         WHEN SUM(calorie) BETWEEN 1800 AND 2500 AND SUM(protein) >= 60 THEN 'Good Intake'
         WHEN SUM(calorie) > 2500 AND SUM(protein) < 50 THEN 'High Calorie, Low Protein'
         WHEN SUM(calorie) < 1500 OR SUM(protein) < 40 THEN 'Low Intake'
         ELSE 'Balanced'
       END AS protein_intake_status
FROM foodlog
GROUP BY patientid, dateof
ORDER BY patientid, dateof;

-- Question 19 : heart rate readings above a certain threshold, for example, greater than 100 bpm:
SELECT 
    patientid,
    hr_date,
    hr_time,
    heartrate
FROM 
    hr
WHERE 
    heartrate > 100
ORDER BY 
    hr_date, hr_time;

/*Question 20 : Classify patients based on HbA1c ranges (Normal, Prediabetes, Diabetes), 
and count how many fall into each category.*/

SELECT 
    CASE 
        WHEN hba1c < 5.7 THEN 'Normal (<5.7)'
        WHEN hba1c BETWEEN 5.7 AND 6.4 THEN 'Prediabetes (5.7–6.4)'
        WHEN hba1c >= 6.5 THEN 'Diabetes (≥6.5)'
        ELSE 'Unknown'
    END AS hba1c_category,
    COUNT(*) AS patient_count
FROM 
    demography
GROUP BY 
    hba1c_category
ORDER BY 
    hba1c_category;

------------End of Category 1 Questions ------------
