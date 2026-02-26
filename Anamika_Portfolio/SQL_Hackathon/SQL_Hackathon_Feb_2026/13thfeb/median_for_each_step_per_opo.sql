/*
 What is the median time from referral → evaluation → approach →authorization → procurement for each opos? 
Reasoning:
This calculation measures the operational efficiency of the entire donor‑management pathway. By computing the
median time between each stage in every opos, we can identify where delays occur, how quickly donors move through 
the process, and whether workflow performance aligns with clinical expectations. I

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
---------------------------
select * from dbo.donor_demographics;
select * from dbo.opo_hospital;
select * from dbo.organ_proc_stage;
SELECT split_part(patientid, '_', 1) AS opo_code FROM dbo.organ_proc_stage group by opo_code;