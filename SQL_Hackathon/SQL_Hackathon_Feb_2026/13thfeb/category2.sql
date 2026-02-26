-- Q1. Rank age group by transplant conversion rate based on DBD and DCD 
--donars  to identify which populations convert most effectively
SELECT
    donor_type,
    age_group,
    total_donors,
    authorized_count,
    procured_count,
    conversion_rate,

  DENSE_RANK() OVER (
        PARTITION BY donor_type
        ORDER BY conversion_rate DESC
    ) AS rank_by_conversion
FROM (
    SELECT d.age_group,

        -- Donor type segmentation
        CASE
            WHEN d.time_brain_death IS NOT NULL THEN 'DBD'
            WHEN d.time_asystole IS NOT NULL THEN 'DCD'
            ELSE 'Unknown'
        END AS donor_type,

        COUNT(*) AS total_donors,

        SUM(CASE WHEN ops.time_authorized IS NOT NULL THEN 1 ELSE 0 END) AS authorized_count,
        SUM(CASE WHEN ops.time_procured  IS NOT NULL THEN 1 ELSE 0 END) AS procured_count,

        ROUND(
            SUM(CASE WHEN ops.time_procured IS NOT NULL THEN 1 ELSE 0 END)::numeric
            / NULLIF(SUM(CASE WHEN ops.time_authorized IS NOT NULL THEN 1 ELSE 0 END), 0),
        2) AS conversion_rate

    FROM dbo.donor_demographics d
   LEFT JOIN dbo.organ_proc_stage ops
        ON d.patientid = ops.patientid

    GROUP BY d.age_group,
        
        CASE
            WHEN d.time_brain_death IS NOT NULL THEN 'DBD'
            WHEN d.time_asystole IS NOT NULL THEN 'DCD'
            ELSE 'Unknown'
        END
) AS sub
ORDER BY donor_type, rank_by_conversion;
-------------------------------------------
--Q2. What is the median time for each steps from referral → evaluation → approach → authorization → procurement  for each opos.
SELECT split_part(patientid, '_', 1) AS opo_code
    ,   -- or ops.opo, ops.opoid, ops.organ_procurement_org (use your actual column)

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
    ) AS median_referral_to_procurement
-------------------------------------------------
--Q3. Ranking of opo based on the count of participating hospital each opos.

select opo_name,
	hospital_count,
	rank() over (order by hospital_count desc) as rank_by_hospital_count
	from
		(select split_part(hospitalid,'_',1) as opo_name,
		count(split_part(hospitalid,'_',2)) as hospital_count 
	
		from dbo.donor_demographics
		group by opo_name)as t
		ORDER BY hospital_count DESC;
------------------------------------------------
--Q.4 Which mechanisms of death have significantly longer evaluation-to-authorization delays (above OPO median)?
WITH base AS (
    SELECT
        dd.patientid,
        pc.mechanism_of_death,
        (ops.time_authorized - ops.time_approached) AS eval_to_auth_delay
    FROM dbo.donor_demographics dd
    JOIN dbo.organ_proc_stage ops
        ON dd.patientid = ops.patientid
    JOIN dbo.patient_cod pc
        ON dd.patientid = pc.patientid
    WHERE split_part(dd.patientid, '_', 1) = 'OPO1'
      AND ops.time_approached IS NOT NULL
      AND ops.time_authorized IS NOT NULL
      AND ops.time_authorized >= ops.time_approached
	 and  (time_authorized - time_approached) > INTERVAL '0 seconds'

),

-- Compute OPO-wide median (must be done in a subquery)
opo_median AS (
    SELECT
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY eval_to_auth_delay) AS opo_median_delay
    FROM base
),

-- Compute mechanism-level medians (also must be done in a subquery)
mech_medians AS (
    SELECT
        mechanism_of_death,
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY eval_to_auth_delay) AS mech_median_delay
    FROM base
    GROUP BY mechanism_of_death
),

-- Add window functions for extra analytics (optional)
with_windows AS (
    SELECT
        b.*,
        mm.mech_median_delay,
        om.opo_median_delay,
        dense_RANK() OVER (ORDER BY mm.mech_median_delay DESC) AS delay_rank
    FROM base b
    JOIN mech_medians mm USING (mechanism_of_death)
    CROSS JOIN opo_median om
)

SELECT DISTINCT
    mechanism_of_death,
    mech_median_delay,
    opo_median_delay,
    delay_rank
FROM with_windows
WHERE mech_median_delay > opo_median_delay
ORDER BY mech_median_delay DESC;

FROM dbo.organ_proc_stage ops
WHERE time_referred   IS NOT NULL
  AND time_approached IS NOT NULL
  AND time_authorized IS NOT NULL
  AND time_procured   IS NOT NULL
  AND time_approached >= time_referred
  AND time_authorized >= time_approached
  AND time_procured   >= time_authorized
GROUP BY opo_code
ORDER BY opo_code;
