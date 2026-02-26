select * from calc_deaths
select * from referrals
create table staging as (select * from referrals);
select * from staging;

--there are 113550 potential organ donors are there whose kins never been approached
select patientid,time_referred,approached,time_approached,authorized,time_authorized,procured,time_procured,transplanted
from staging where approached = 'false';

---19,551 donars kin been approached for procurement autherization
select patientid,time_referred,approached,time_approached,authorized,time_authorized,procured,time_procured,transplanted
from staging where approached = 'true';

--Total number of potential donars
select count(*) from staging;

ALTER TABLE staging
ALTER COLUMN time_referred TYPE TIMESTAMP
USING time_referred::TIMESTAMP,
ALTER COLUMN time_approached TYPE TIMESTAMP
USING time_approached::TIMESTAMP,
ALTER COLUMN time_authorized TYPE TIMESTAMP
USING time_authorized::TIMESTAMP,
ALTER COLUMN time_procured TYPE TIMESTAMP
USING time_procured::TIMESTAMP,
ALTER COLUMN time_asystole TYPE TIMESTAMP
USING time_asystole::TIMESTAMP,
ALTER COLUMN time_brain_death TYPE TIMESTAMP
USING time_brain_death::TIMESTAMP
;
---cleaning for blood group
---set the blod group value
select distinct(abo_rh) from staging;
update staging
set abo_rh=
case
	when trim(abo_rh) ='Positive' then '+'
	when trim(abo_rh) ='Negative' then '-'
	else abo_rh
end;
select distinct(abo_rh)  from staging;

--add new column blood group
alter table staging 
add column blood_group varchar(20);

update staging
set blood_group =( abo_bloodtype||abo_rh );
select distinct blood_group from staging where blood_group is not null;
--- drop column abo_bloodtype and abo_rh
alter table staging
drop column abo_bloodtype, 
drop column abo_rh ;

-----adding one column as time of death, vaulues are either coming from tim_asystole or time_brain_death
ALTER TABLE staging
ADD COLUMN time_of_death timestamp;

UPDATE staging
SET time_of_death = COALESCE(time_asystole, time_brain_death);

select time_asystole,time_brain_death,time_of_death from staging where time_of_death is not null;

----calculate the number of daily potential donars based on their time of death
SELECT 
    DATE(time_of_death) AS death_date,
    COUNT(*) AS donor_count
FROM staging
WHERE time_of_death IS NOT NULL
GROUP BY DATE(time_of_death)
ORDER BY death_date;

----count of donar based on year of death
SELECT 
    EXTRACT(YEAR FROM time_of_death) AS death_year,
    COUNT(*) AS donor_count
FROM staging
WHERE time_of_death IS NOT NULL
GROUP BY death_year
ORDER BY death_year;
---count of donar years and month
SELECT 
    TO_CHAR(time_of_death, 'YYYY-MM') AS death_month,
    COUNT(*) AS donor_count
FROM staging
WHERE time_of_death IS NOT NULL
GROUP BY death_month
ORDER BY death_month;
-----count of potential donar in specific window
SELECT COUNT(*) AS donor_count
FROM staging
WHERE time_of_death >= '2030-01-01'
  AND time_of_death <  '2034-01-01';

----testing function


CREATE OR REPLACE FUNCTION donor_counts_by_opo_date(
    p_opo TEXT,
    p_date DATE
)
RETURNS TABLE (
    period_type TEXT,
    period_value TEXT,
    donor_count INTEGER
)
LANGUAGE sql
AS $$
    (
        -- Daily
        SELECT 
            'daily' AS period_type,
            TO_CHAR(time_of_death, 'YYYY-MM-DD') AS period_value,
            COUNT(*) AS donor_count
        FROM staging
        WHERE opo = p_opo
          AND DATE(time_of_death) = p_date
        GROUP BY 1, 2
    )
    UNION ALL
    (
        -- Weekly
        SELECT 
            'weekly' AS period_type,
            TO_CHAR(time_of_death, 'IYYY-"W"IW') AS period_value,
            COUNT(*) AS donor_count
        FROM staging
        WHERE opo = p_opo
          AND DATE(time_of_death) = p_date
        GROUP BY 1, 2
    )
    UNION ALL
    (
        -- Yearly
        SELECT 
            'yearly' AS period_type,
            EXTRACT(YEAR FROM time_of_death)::TEXT AS period_value,
            COUNT(*) AS donor_count
        FROM staging
        WHERE opo = p_opo
          AND DATE(time_of_death) = p_date
        GROUP BY 1, 2
    )
    ORDER BY period_type, period_value;
$$;

---call the funtion
SELECT * FROM donor_counts_by_opo_date('OPO2', '2036-11-24');

select opo, date(time_of_death) from staging




-----

---9494 patient gone through procurement, time taken from time reffered to time procurement
SELECT patientid, time_procured- time_referred AS full_process_time
FROM staging where approached = 'true'and time_procured is not null;

---average time for procument(this is giving  3 days 26hrs 3 mins..)
SELECT avg( time_procured- time_referred )AS average_process_time
FROM staging where approached = 'true'and time_procured is not null;

--this is giving the average time in standard form 4 days 2 hrs...
SELECT justify_interval(avg_time_diff)
FROM ( SELECT AVG(time_procured - time_referred) AS avg_time_diff FROM staging ) t;

--longest processing time is in opo6
select opo, (time_procured- time_referred) AS full_process_time from staging
where (time_procured- time_referred) =(SELECT max( time_procured- time_referred) AS full_process_time
				FROM staging where approached = 'true'and time_procured is not null)
				
--shortest processing time opo 4, one patient is procured even before referral
select opo,patientid,time_referred,time_procured, (time_procured- time_referred) AS full_process_time from staging
where (time_procured- time_referred) =(SELECT min( time_procured- time_referred) AS full_process_time
				FROM staging where approached = 'true'and time_procured is not null)

--seeing data of that patient
select * from staging where patientid = 'OPO4_P145446'

--checking different timestamps of patient id OPO4_P145446
select time_asystole,time_referred,time_approached,time_authorized,time_procured from staging where patientid = 'OPO4_P145446';

--checking is there any more patient who has been procurred before refferal
select patientid from staging where time_procured < time_referred;

--referal count per opo
select * from staging;
select opo, count(*),min(age) as yongest,  max(age) as oldest 
from staging group by opo;
select distinct outcome_lung_right from staging;


-----
select * from calc_deaths
select distinct weight  from staging


select * from calc_deaths
