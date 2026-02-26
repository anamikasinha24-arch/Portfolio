/* 
Which mechanisms of death have significantly longer evaluation-to-authorization delays (above OPO median)?
*/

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
--------------------------------
