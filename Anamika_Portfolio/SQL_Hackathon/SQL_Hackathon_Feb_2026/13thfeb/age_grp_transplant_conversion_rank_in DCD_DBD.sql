/*
1.“This analysis ranks age groups by transplant conversion rate within DBD and DCD donors 
to identify which populations convert most effectively and where losses occur in the donation pathway. 
Segmenting by donor type highlights meaningful age‑related differences in authorization and procurement performance, 
supporting targeted operational improvement.”

Reasoning: 

Ranking age groups by conversion rate, split by DBD and DCD, reveals which populations contribute most to successful
donation and where losses occur in the donor pathway. This segmentation uncovers age‑driven differences in authorization, 
procurement, and organ viability.

*/

SELECT
    donor_type,
    age_group,
    total_donors,
    authorized_count,
    procured_count,
    conversion_rate,

    RANK() OVER (
        PARTITION BY donor_type
        ORDER BY conversion_rate DESC
    ) AS rank_by_conversion
FROM (
    SELECT
        -- Age segmentation
        CASE
            WHEN d.age < 18 THEN '0-17'
            WHEN d.age BETWEEN 18 AND 34 THEN '18-34'
            WHEN d.age BETWEEN 35 AND 49 THEN '35-49'
            WHEN d.age BETWEEN 50 AND 64 THEN '50-64'
            ELSE '65+'
        END AS age_group,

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
    JOIN dbo.organ_proc_stage ops
        ON d.patientid = ops.patientid

    GROUP BY
        CASE
            WHEN d.age < 18 THEN '0-17'
            WHEN d.age BETWEEN 18 AND 34 THEN '18-34'
            WHEN d.age BETWEEN 35 AND 49 THEN '35-49'
            WHEN d.age BETWEEN 50 AND 64 THEN '50-64'
            ELSE '65+'
        END,
        CASE
            WHEN d.time_brain_death IS NOT NULL THEN 'DBD'
            WHEN d.time_asystole IS NOT NULL THEN 'DCD'
            ELSE 'Unknown'
        END
) AS sub
ORDER BY donor_type, rank_by_conversion;
