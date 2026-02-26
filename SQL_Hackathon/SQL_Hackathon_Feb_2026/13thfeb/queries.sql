/*
Given an OPO and a specific date, how many authorized donors died on that date, summarized at daily,
 weekly, and yearly levels?” (done by using public schema, need to redo it)
*/


--Rank age group by transplant conversion rate

SELECT
    age_group,
    total_donors,
    authorized_percent,
    procured_count,
    conversion_rate,

    RANK() OVER (ORDER BY conversion_rate DESC) AS rank_by_conversion
FROM (
    SELECT
        CASE
            WHEN d.age < 18 THEN '0-17'
            WHEN d.age BETWEEN 18 AND 34 THEN '18-34'
            WHEN d.age BETWEEN 35 AND 49 THEN '35-49'
            WHEN d.age BETWEEN 50 AND 64 THEN '50-64'
            ELSE '65+'
        END AS age_group,

        COUNT(*) AS total_donors,

        (SUM(CASE WHEN ops.time_authorized IS NOT NULL THEN 1 ELSE 0 END) AS authorized_percent,
        SUM(CASE WHEN ops.time_procured  IS NOT NULL THEN 1 ELSE 0 END) AS procured_count,

        round(SUM(CASE WHEN ops.time_procured IS NOT NULL THEN 1 ELSE 0 END)::numeric
        / NULLIF(SUM(CASE WHEN ops.time_authorized IS NOT NULL THEN 1 ELSE 0 END), 0),2)
        AS conversion_rate
    FROM dbo.donor_demographics d
    JOIN dbo.organ_proc_stage ops
        ON d.patientid = ops.patientid
    GROUP BY
        CASE
            WHEN d.age < 18 THEN '0-17'
            WHEN d.age BETWEEN 18 AND 34 THEN '18-34'
            WHEN d.age BETWEEN 35 AND 49 THEN '35-49'
            WHEN d.age BETWEEN 50 AND 64 THEN '50-64'
            ELSE '65+'
        END
) AS sub
ORDER BY rank_by_conversion;
----------------------------------
--Ranks mechanisms of death by procurement success rate. using schema (patient_cod + organ_proc_stage).

SELECT
    mechanism_of_death,
    total_cases,
    total_procured,
    procurement_rate,
    RANK() OVER (ORDER BY procurement_rate DESC) AS rank_by_procurement
FROM (
    SELECT
        cod.mechanism_of_death,
        COUNT(*) AS total_cases,
        SUM(CASE WHEN ops.time_procured IS NOT NULL THEN 1 ELSE 0 END) AS total_procured,

       round( SUM(CASE WHEN ops.time_procured IS NOT NULL THEN 1 ELSE 0 END)::numeric
        / NULLIF(COUNT(*), 0),2) AS procurement_rate
    FROM dbo.patient_cod cod
    JOIN dbo.organ_proc_stage ops
        ON cod.patientid = ops.patientid
    GROUP BY cod.mechanism_of_death
) AS sub
ORDER BY rank_by_procurement;

---------------------------------------
--What is the median time from referral → evaluation → approach → authorization → procurement? 
SELECT
    -- Median referral → approach
    PERCENTILE_CONT(0.5) WITHIN GROUP (
        ORDER BY (time_approached - time_referred)
    ) AS median_referral_to_approach,

    -- Median approach → authorization
    PERCENTILE_CONT(0.5) WITHIN GROUP (
        ORDER BY (time_authorized - time_approached)
    ) AS median_approach_to_authorization,

	
    -- Median authorization → procurement
    PERCENTILE_CONT(0.5) WITHIN GROUP (
        ORDER BY (time_procured - time_authorized)
    ) AS median_authorization_to_procurement,


    -- Median referral → procurement (total process time)
    PERCENTILE_CONT(0.5) WITHIN GROUP (
        ORDER BY (time_procured - time_referred)
    ) AS median_time_referral_to_procurement,
	 --RANK() OVER (ORDER BY procurement_rate DESC) AS rank_by_procurement
	 RANK() over(Order BY median_time_referral_to_procurement desc ) as rank_by_comp_process_time

	

FROM dbo.organ_proc_stage
WHERE time_referred   IS NOT NULL
  AND time_approached IS NOT NULL
  AND time_authorized IS NOT NULL
  AND time_procured   IS NOT NULL
  AND time_approached >= time_referred
  AND time_authorized >= time_approached
  AND time_procured   >= time_authorized;
-------------------------------
/*
Q.For each OPO and year, what is the gap between CALC deaths (expected potential) and actual referrals (real notifications)?”
*/


-----using catual tables it is giving some meaningful information
SELECT
    cd.opo,
    cd.year,
    cd.calc_deaths,

    COUNT(r.patientid) AS actual_referrals,

    cd.calc_deaths - COUNT(r.patientid) AS gap
FROM public.calc_deaths cd
LEFT JOIN public.referrals r
    ON r.opo = cd.opo
   AND r.referral_year = cd.year
GROUP BY cd.opo, cd.year, cd.calc_deaths
ORDER BY cd.opo, cd.year;
----- using dbo actual referal is giving 0
SELECT
    cd.opo,
    cd.year,
    cd.calc_deaths,

    COUNT(d.patientid) AS actual_referrals,

    cd.calc_deaths - COUNT(d.patientid) AS gap
FROM public.calc_deaths cd
LEFT JOIN dbo.opo_hospital oh
    ON oh.opo = cd.opo
LEFT JOIN dbo.donor_demographics d
    ON d.hospitalid = oh.hospitalid
   AND EXTRACT(YEAR FROM d.time_of_death) = cd.year
GROUP BY cd.opo, cd.year, cd.calc_deaths
ORDER BY cd.opo, cd.year;
-----------trying with gunjans suggestion

--
(select o.opo, extract(year from dd.time_of_death) as death_year,count(dd.patientid)
from dbo.opo_hospital o
join dbo.donor_demographics dd
on dd.hospitalid = o.hospitalid
where dd.time_of_death is not null
group by o.opo,death_year
order by  o.opo,death_year)

SELECT
    cd.opo,
    cd.year,
    cd.calc_deaths,

    COALESCE(actual.actual_deaths, 0) AS actual_deaths,

    cd.calc_deaths - COALESCE(actual.actual_deaths, 0) AS gap
FROM public.calc_deaths cd
LEFT JOIN (
    SELECT
        oh.opo,
        EXTRACT(YEAR FROM dd.time_of_death) AS death_year,
        COUNT(dd.patientid) AS actual_deaths
    FROM dbo.opo_hospital oh
    JOIN dbo.donor_demographics dd
        ON dd.hospitalid = oh.hospitalid
    WHERE dd.time_of_death IS NOT NULL
    GROUP BY oh.opo, death_year
) actual
    ON actual.opo = cd.opo
   AND actual.death_year = cd.year
ORDER BY cd.opo, cd.year;
/*


*/

--A. Compute procurement timing separately for DCD vs. DBD
SELECT
    CASE
        WHEN dd.time_asystole IS NOT NULL THEN 'DCD'
        WHEN dd.time_brain_death IS NOT NULL THEN 'DBD'
        ELSE 'Unknown'
    END AS donor_type,

    PERCENTILE_CONT(0.5) WITHIN GROUP (
        ORDER BY (
            CASE
                WHEN dd.time_asystole IS NOT NULL
                    THEN (ops.time_procured - dd.time_asystole)
                ELSE (ops.time_procured - dd.time_brain_death)
            END
        )
    ) AS median_time_to_procurement

FROM dbo.donor_demographics dd
JOIN dbo.organ_proc_stage ops
    ON dd.patientid = ops.patientid
WHERE ops.time_procured IS NOT NULL
GROUP BY donor_type;

-----
SELECT
    cod.mechanism_of_death,
    PERCENTILE_CONT(0.5) WITHIN GROUP (
        ORDER BY (ops.time_procured - COALESCE(dd.time_asystole, dd.time_brain_death))
    ) AS median_time_to_procurement
FROM dbo.patient_cod cod
JOIN dbo.donor_demographics dd
    ON cod.patientid = dd.patientid
JOIN dbo.organ_proc_stage ops
    ON dd.patientid = ops.patientid
WHERE ops.time_procured IS NOT NULL
GROUP BY cod.mechanism_of_death
ORDER BY median_time_to_procurement;


----
SELECT
    CASE
        WHEN dd.time_asystole IS NOT NULL THEN 'DCD'
        WHEN dd.time_brain_death IS NOT NULL THEN 'DBD'
        ELSE 'Unknown'
    END AS donor_type,

    -- Median time from death → procurement
    PERCENTILE_CONT(0.5) WITHIN GROUP (
        ORDER BY (ops.time_procured - dd.time_of_death)
    ) AS median_time_death_to_procurement,

    -- Median time from asystole → procurement (DCD only)
    PERCENTILE_CONT(0.5) WITHIN GROUP (
        ORDER BY (ops.time_procured - dd.time_asystole)
    ) FILTER (WHERE dd.time_asystole IS NOT NULL)
        AS median_asystole_to_procurement,

    -- Median time from brain death → procurement (DBD only)
    PERCENTILE_CONT(0.5) WITHIN GROUP (
        ORDER BY (ops.time_procured - dd.time_brain_death)
    ) FILTER (WHERE dd.time_brain_death IS NOT NULL)
        AS median_brain_death_to_procurement

FROM dbo.donor_demographics dd
JOIN dbo.organ_proc_stage ops
    ON dd.patientid = ops.patientid
WHERE ops.time_procured IS NOT NULL
  AND dd.time_of_death IS NOT NULL
GROUP BY donor_type
ORDER BY donor_type;
----------------------new query
---Ranking of opo based on the count of participating hospital each opo
select opo_name,
	hospital_count,
	rank() over (order by hospital_count desc) as rank_by_hospital_count
	from
		(select split_part(hospitalid,'_',1) as opo_name,
		count(split_part(hospitalid,'_',2)) as hospital_count 
	
		from dbo.donor_demographics
		group by opo_name)as t
		ORDER BY hospital_count DESC;
----------------------------
---adding agegroup column in donar demographic

create type age_group_enum as enum(
	'Infant',
	'Child',
	'Teen',
	'Adult',
	'Senior',
	'Geriatric'
);
ALTER TABLE dbo.donor_demographics
ADD COLUMN age_group age_group_enum;

UPDATE dbo.donor_demographics
SET age_group = CASE
    WHEN age < 3 THEN 'Infant'::age_group_enum
    WHEN age < 13 THEN 'Child'::age_group_enum
    WHEN age < 19 THEN 'Teen'::age_group_enum
    WHEN age < 56 THEN 'Adult'::age_group_enum
    WHEN age < 76 THEN 'Senior'::age_group_enum
    ELSE 'Geriatric'::age_group_enum
END;
--Matching the data
SELECT  COUNT(*) as Total,
       CASE
           WHEN age < 3 THEN 'Infant'
           WHEN age < 13 THEN 'Child'
           WHEN age < 19 THEN 'Teen'
           WHEN age < 56 THEN 'Adult'
           WHEN age < 76 THEN 'Senior'
           ELSE 'Geriatric'
       END AS calculated_group
FROM dbo.donor_demographics
GROUP BY calculated_group;

SELECT  COUNT(*) as Total,age_group
FROM dbo.donor_demographics
GROUP BY age_group;
