--Cat2
/*
1.“This analysis ranks age groups by transplant conversion rate within DBD and DCD donors to identify 
which populations convert most effectively and where losses occur in the donation pathway. Segmenting 
by donor type highlights meaningful age‑related differences in authorization and procurement performance, 
supporting targeted operational improvement.”

*/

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
---------------------------------------------------
/*
Q2. What is the median time for each steps from referral → evaluation → approach → authorization → procurement  for each opos.
*/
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
----------------------------------
--ranking opo besed on hospital participation count
select opo_name,
	hospital_count,
	rank() over (order by hospital_count desc) as rank_by_hospital_count
	from
		(select split_part(hospitalid,'_',1) as opo_name,
		count(split_part(hospitalid,'_',2)) as hospital_count 
	
		from dbo.donor_demographics
		group by opo_name)as t
		ORDER BY hospital_count DESC;
