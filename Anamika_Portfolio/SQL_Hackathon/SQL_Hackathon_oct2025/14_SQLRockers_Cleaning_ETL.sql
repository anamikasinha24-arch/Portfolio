-- cleaning Steps starts 
/* Change the PatientId datatype from text to integer for indexing 
it creates unique index while creating primary/foreign key to establish relationsip
*/

ALTER TABLE demography
ALTER COLUMN patientid TYPE integer
USING patientid::integer;

ALTER TABLE demography
ADD CONSTRAINT demography_pk PRIMARY KEY (patientid);

ALTER TABLE demography
ALTER COLUMN hba1c TYPE NUMERIC(2,1) USING hba1c::NUMERIC(2,1);

----** cleanign foodlog table
ALTER TABLE foodlog
ALTER COLUMN patientid TYPE integer
USING patientid::integer;

ALTER TABLE foodlog
ADD CONSTRAINT foodlog_patientid_fk
FOREIGN KEY (patientid)
REFERENCES demography(patientid)
ON UPDATE CASCADE
ON DELETE CASCADE;

CREATE INDEX idx_food_patientid ON foodlog(patientid);
CREATE INDEX idx_food_patient_date ON foodlog(patientid, dateof);

---------------------
-- creating staging table and do all the cleaning steps and Insert to data from RAW table "hr"
-- and run insert query to reload the data. This saves the execution time.
CREATE TABLE IF NOT EXISTS public.hr_final
(
    patientid integer , 
    hr_date date  ,
    hr_time time ,
	heartrate numeric(5,2) 
)
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public.hr_final OWNER to postgres;

INSERT INTO public.hr_final 
SELECT CAST(sub.patientid AS INTEGER),
  sub.normalized_timeof::DATE AS hr_date,
  sub.normalized_timeof::TIME AS hr_time,  
  CAST(sub.hr AS NUMERIC(5,2)) AS heartrate 
  FROM (
  SELECT *, 
    CASE
      WHEN timeof ~ '^\d{2}/\d{2}/\d{2} \d{2}:\d{2}$' THEN
        TO_TIMESTAMP(timeof, 'MM/DD/YY HH24:MI')
      WHEN timeof ~ '^\d{1}/\d{2}/\d{2} \d{2}:\d{2}$' THEN
        TO_TIMESTAMP(timeof, 'MM/DD/YY HH24:MI')
      WHEN timeof ~ '^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$' THEN
        TO_TIMESTAMP(timeof, 'YYYY-MM-DD HH24:MI:SS')
	 WHEN timeof ~ '^\d{1}/\d{2}/\d{2} \d{1}:\d{2}$' THEN
        TO_TIMESTAMP(timeof, 'MM/DD/YY HH24:MI')
      ELSE NULL
    END AS normalized_timeof
  FROM public.hr
) AS sub;

----------------dexcom table creation and split the timestamp data and formatted 
-- Regex is used as we have different date time patterns
CREATE TABLE IF NOT EXISTS public.dexcom_final
(    patientid integer,
    indexval integer ,
    dexcom_time time,
	dexcom_date date,
    eventtype text ,
    sourcedeviceid text ,
    glucosevalue integer 
      )
TABLESPACE pg_default;

ALTER TABLE IF EXISTS public.dexcom OWNER to postgres;
	
INSERT INTO public.dexcom_final 
SELECT CAST(a.patientid AS INTEGER),
  CAST(a.indexval as INTEGER),
    a.normalized_timeof::TIME AS dexcom_time, 
   a.normalized_timeof::DATE AS dexcom_date,
  a.eventtype as TEXT,
  a. sourcedeviceid text,
  CAST(a.glucosevaluemgdl as INTEGER)
   FROM (
 SELECT *, 
    CASE
      WHEN timeof ~ '^\d{2}/\d{2}/\d{4} \d{2}:\d{2}$' THEN
        TO_TIMESTAMP(timeof, 'MM/DD/YY HH24:MI')
		WHEN timeof ~ '^\d{2}/\d{1}/\d{4} \d{1}:\d{2}$' THEN
        TO_TIMESTAMP(timeof, 'MM/DD/YY HH24:MI')
		WHEN timeof ~ '^\d{1}/\d{2}/\d{4} \d{2}:\d{2}$' THEN
        TO_TIMESTAMP(timeof, 'MM/DD/YY HH24:MI')
		WHEN timeof ~ '^\d{2}/\d{2}/\d{4} \d{1}:\d{2}$' THEN
        TO_TIMESTAMP(timeof, 'MM/DD/YY HH24:MI')
      WHEN timeof ~ '^\d{1}/\d{2}/\d{4} \d{1}:\d{2}$' THEN
        TO_TIMESTAMP(timeof, 'MM/DD/YY HH24:MI')
      WHEN timeof ~ '^\d{1}/\d{1}/\d{4} \d{1}:\d{2}$' THEN
        TO_TIMESTAMP(timeof, 'MM/DD/YY HH24:MI') 
		WHEN timeof ~ '^\d{1}/\d{1}/\d{4} \d{2}:\d{2}$' THEN
        TO_TIMESTAMP(timeof, 'MM/DD/YY HH24:MI')      
	  WHEN timeof ~ '^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}.\d{3}$' THEN
        TO_TIMESTAMP(timeof, 'YYYY-MM-DD HH24:MI:SS.MS')
      ELSE NULL
	  End AS normalized_timeof 
  FROM public.dexcom 
) AS a;

-- eventype Excercise has only 2 rows which is not much significant, so we are deleting it
delete from dexcom_final where eventtype='Exercise';

--EDA table creation
CREATE TABLE IF NOT EXISTS public.eda_final
( 
 patientid integer,
    eda_date date ,
    eda_time  time,
	eda numeric(8,6)
   
)TABLESPACE pg_default;

ALTER TABLE IF EXISTS public.eda_final OWNER to postgres;

INSERT INTO public.eda_final 
SELECT CAST(sub.patientid AS INTEGER),
  sub.normalized_timeof::DATE AS eda_date,
  sub.normalized_timeof::TIME AS eda_time,  
  CAST(sub.eda AS NUMERIC(8,6)) AS eda 
  FROM (
  SELECT *, 
    CASE
      WHEN timeof ~ '^\d{2}/\d{2}/\d{2} \d{2}:\d{2}$' THEN
        TO_TIMESTAMP(timeof, 'MM/DD/YY HH24:MI')
      WHEN timeof ~ '^\d{1}/\d{2}/\d{2} \d{2}:\d{2}$' THEN
        TO_TIMESTAMP(timeof, 'MM/DD/YY HH24:MI')
      WHEN timeof ~ '^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}.\d{3}$' THEN
        TO_TIMESTAMP(timeof, 'YYYY-MM-DD HH24:MI:SS.MS')
      ELSE NULL
    END AS normalized_timeof
  FROM public.eda 
) AS sub;	


-----------------------------ibi table creation with cleaning
CREATE TABLE IF NOT EXISTS public.ibi_final
(
patientid integer,
ibi_date date,
    ibi_time time,
	ibi numeric(8,6)
    
)TABLESPACE pg_default;

ALTER TABLE IF EXISTS public.ibi_final
    OWNER to postgres;

INSERT INTO public.ibi_final 
SELECT CAST(sub.patientid AS INTEGER),
  sub.normalized_timeof::DATE AS ibi_date,
  sub.normalized_timeof::TIME AS ibi_time,  
  CAST(sub.ibi AS NUMERIC(8,6)) AS ibi 
  FROM (
  SELECT *, 
    cast(timeof as timestamp)	AS normalized_timeof
  FROM public.ibi 
) AS sub;	

-- temperature table creation with cleaning
CREATE TABLE IF NOT EXISTS public.temperature_final
(
	patientid integer,
	temp_date date,
    temp_time time,
	temperature numeric(4,2)
    
)TABLESPACE pg_default;

ALTER TABLE IF EXISTS public.temperature_final OWNER to postgres;

INSERT INTO public.temperature_final 
SELECT CAST(a.patientid AS INTEGER),
  a.normalized_timeof::DATE AS temp_date,
  a.normalized_timeof::TIME AS temp_time,  
  CAST(a.temparature AS NUMERIC(4,2)) AS temperature 
  FROM (
 SELECT *, 
    CASE
      WHEN timeof ~ '^\d{2}/\d{2}/\d{2} \d{2}:\d{2}$' THEN
        TO_TIMESTAMP(timeof, 'MM/DD/YY HH24:MI')
      WHEN timeof ~ '^\d{1}/\d{2}/\d{2} \d{2}:\d{2}$' THEN
        TO_TIMESTAMP(timeof, 'MM/DD/YY HH24:MI')
      WHEN timeof ~ '^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}.\d{3}$' THEN
        TO_TIMESTAMP(timeof, 'YYYY-MM-DD HH24:MI:SS.MS')
      ELSE NULL
	  End AS normalized_timeof
  FROM public.temperature 
) AS a;	


/* foodlog table cleanign steps . 
we are not rec-reating it as the date and time column are seperate and in right format*/

ALTER TABLE foodlog
ALTER COLUMN patientid TYPE integer USING patientid::integer,
ALTER COLUMN dateof TYPE DATE USING dateof::DATE;

ALTER TABLE foodlog RENAME COLUMN timeof TO time_start;

ALTER TABLE foodlog
DROP COLUMN time_begin,
DROP COLUMN time_of_day;

-- update the time_start column with only time hh:min:sec . few data has date and time has also updated.
ALTER TABLE foodlog
ALTER COLUMN time_start TYPE TIME
USING CASE
  WHEN time_start ~ '^\d{1,2}:\d{2}:\d{2}$' THEN time_start::TIME
  WHEN time_start ~ '^\d{1,2}:\d{2}$' THEN (time_start || ':00')::TIME
  WHEN time_start ~ '^\d{1,2}/\d{1,2}/\d{4} \d{1,2}:\d{2}$' THEN TO_TIMESTAMP(time_start, 'MM/DD/YYYY HH24:MI')::TIME
  ELSE NULL
END;

-- update the time column with right format
ALTER TABLE foodlog
ALTER COLUMN time_end TYPE TIME
USING CASE
  WHEN time_end ~ '^\d{1,2}:\d{2}:\d{2}$' THEN time_end::TIME
  WHEN time_end ~ '^\d{1,2}:\d{2}$' THEN (time_end || ':00')::TIME
  ELSE NULL
END;

-- amount column has mixed text. move the text part to unit and retain the numeric part alone
-- eg. amount: half and unit : omlet. we updated unit column as half omlet makeing amount null 
UPDATE foodlog
SET 
    amount = CASE
        WHEN amount ~ '^[0-9]+(\.[0-9]+)?$' 
            THEN amount::NUMERIC
        WHEN amount ~ '^[0-9]+/[0-9]+' 
            THEN (split_part(amount, '/', 1)::NUMERIC 
                 / split_part(regexp_replace(amount, '\s.*', ''), '/', 2)::NUMERIC)
        WHEN amount ~ '^[0-9]+(\.[0-9]+)?\s+[A-Za-z]' 
            THEN regexp_replace(amount, '^([0-9.]+).*', '\1')::NUMERIC
        ELSE NULL
    END,
    unit = CASE
        WHEN amount ~ '^[0-9]+(\.[0-9]+)?$' 
            THEN unit
        WHEN amount ~ '^[0-9]+/[0-9]+' 
            THEN trim(regexp_replace(amount, '^[0-9/]+\s*', '')) || COALESCE(' ' || unit, '')
        WHEN amount ~ '^[0-9]+(\.[0-9]+)?\s+[A-Za-z]' 
            THEN trim(regexp_replace(amount, '^[0-9.]+\s*', '')) || COALESCE(' ' || unit, '')
        ELSE amount || COALESCE(' ' || unit, '')
    END
WHERE amount ~ '[A-Za-z]';

ALTER TABLE foodlog
ALTER COLUMN amount TYPE NUMERIC USING amount::NUMERIC,
ALTER COLUMN calorie TYPE NUMERIC USING calorie::NUMERIC,
ALTER COLUMN total_carb TYPE NUMERIC USING total_carb::NUMERIC,
ALTER COLUMN dietary_fiber TYPE NUMERIC USING dietary_fiber::NUMERIC,
ALTER COLUMN sugar TYPE NUMERIC USING sugar::NUMERIC,
ALTER COLUMN protein TYPE NUMERIC USING protein::NUMERIC,
ALTER COLUMN total_fat TYPE NUMERIC USING total_fat::NUMERIC;

-- searched food column is null, so we are updating the data from logged_food
UPDATE foodlog
SET searched_food = logged_food
WHERE searched_food IS NULL AND logged_food IS NOT NULL;

--*******Important ******----------
/* we are updating the amount column NULL values extracted from logged_food column. 
-- this step we are adding it to the Advanced (Category 3) file as we have created UDF to do this. 
*/

--- End of foodlog cleanign steps

-- remove old tables and add constraints to new tables
----Dropping old tables 
Drop table hr;
Drop table dexcom;
Drop table eda;
Drop table ibi;
Drop table temperature;

------- Renaming new cleaned tables with old names for consistency
Alter table hr_final Rename to hr;
ALTER TABLE eda_final RENAME TO eda;
ALTER TABLE ibi_final RENAME TO ibi;
ALTER TABLE temperature_final RENAME TO temperature;
ALTER TABLE dexcom_final RENAME TO dexcom;

-- Adding Foreign key to all child tables
ALTER TABLE hr
ADD CONSTRAINT hr_patientid_fk
FOREIGN KEY (patientid)
REFERENCES demography(patientid)
ON UPDATE CASCADE
ON DELETE CASCADE;

-- creating index to retieve the data faster as we have large data.
CREATE INDEX idx_hr_patientid ON hr(patientid);
CREATE INDEX idx_heartrate_patient_date ON hr(patientid, hr_date);

--- dexccom 
ALTER TABLE dexcom
ADD CONSTRAINT dexcom_patientid_fk
FOREIGN KEY (patientid)
REFERENCES demography(patientid)
ON UPDATE CASCADE
ON DELETE CASCADE;

CREATE INDEX idx_dex_patientid ON dexcom(patientid);
CREATE INDEX idx_dexcom_patient_date ON dexcom(patientid, dexcom_date);

-- temperature
ALTER TABLE temperature
ADD CONSTRAINT temperature_patientid_fk
FOREIGN KEY (patientid)
REFERENCES demography(patientid)
ON UPDATE CASCADE
ON DELETE CASCADE;

CREATE INDEX idx_temperature_patientid ON temperature(patientid);
CREATE INDEX idx_temp_patient_date ON temperature(patientid, temp_date);

-- ibi
ALTER TABLE ibi
ADD CONSTRAINT ibi_patientid_fk
FOREIGN KEY (patientid)
REFERENCES demography(patientid)
ON UPDATE CASCADE
ON DELETE CASCADE;

CREATE INDEX idx_ibi_patientid ON ibi(patientid);
CREATE INDEX idx_ibi_patient_date ON ibi(patientid, ibi_date);

--- eda

ALTER TABLE eda
ADD CONSTRAINT eda_patientid_fk
FOREIGN KEY (patientid)
REFERENCES demography(patientid)
ON UPDATE CASCADE
ON DELETE CASCADE;

CREATE INDEX idx_eda_patientid ON eda(patientid);
CREATE INDEX idx_eda_patient_date ON eda(patientid, eda_date);


--*******Important ******----------
/* we are updating the amount column NULL values extracted from logged_food column. 
-- this step we are adding it to the Advanced (Category 3) file as we have created UDF to do this. 
as next file please execute 14_SQLRockers_Advanced.sql file.
*/

-- End of cleanign Steps