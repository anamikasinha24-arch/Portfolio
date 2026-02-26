/*
.This analysis reconstructs each donor’s actual workflow timeline
 and compares it to the ideal Referral → Approach → Authorization
 → Procurement sequence, identifying missing stages, out‑of‑order
 events, and delay intervals to evaluate the completeness and
 integrity of the donor pathway.

 Reasoning:
  it reveals where the workflow breaks down, highlights missing or out‑of‑order stages that distort operational 
metrics, and quantifies delays that directly affect authorization and procurement outcomes. By turning each 
donor’s timeline into a clear, comparable pathway, it strengthens data integrity and gives OPOs a reliable
 foundation for performance improvement.
*/
---------------------------
CREATE OR REPLACE FUNCTION fn_reconstruct_donor_journey(
    in_opo text
)
RETURNS TABLE (
    patient_id text,
    stage_path text,
    missing_stages text,
    out_of_order text,
    referral_to_approach_hr numeric,
    approach_to_auth_hr numeric,
    auth_to_procure_hr numeric,
    cumulative_hr numeric,
    completeness_score integer
)
LANGUAGE plpgsql
AS $$
BEGIN
    RETURN QUERY
    WITH base AS (
        SELECT
            dd.patientid,
            ops.time_referred,
            ops.time_approached,
            ops.time_authorized,
            ops.time_procured
        FROM dbo.donor_demographics dd
        LEFT JOIN dbo.organ_proc_stage ops
            ON dd.patientid = ops.patientid
        WHERE split_part(dd.patientid, '_', 1) = in_opo
    )
    SELECT
        patientid,

        -- Stage Path
        CONCAT(
            'Referral',
            CASE WHEN time_approached IS NULL THEN ' → [Missing Approach]'
                 ELSE ' → Approach' END,
            CASE WHEN time_authorized IS NULL THEN ' → [Missing Authorization]'
                 ELSE ' → Authorization' END,
            CASE WHEN time_procured IS NULL THEN ' → [Missing Procurement]'
                 ELSE ' → Procurement' END
        ) AS stage_path,

        -- Missing Stages
        CONCAT(
            CASE WHEN time_approached IS NULL THEN 'Approach ' ELSE '' END,
            CASE WHEN time_authorized IS NULL THEN 'Authorization ' ELSE '' END,
            CASE WHEN time_procured IS NULL THEN 'Procurement ' ELSE '' END
        ) AS missing_stages,

        -- Out-of-order flags
        CASE 
            WHEN (time_approached < time_referred)
              OR (time_authorized < time_approached)
              OR (time_procured < time_authorized)
            THEN 'Yes' ELSE 'No'
        END AS out_of_order,

        -- Delays
        EXTRACT(EPOCH FROM (time_approached - time_referred))/3600 AS referral_to_approach_hr,
        EXTRACT(EPOCH FROM (time_authorized - time_approached))/3600 AS approach_to_auth_hr,
        EXTRACT(EPOCH FROM (time_procured - time_authorized))/3600 AS auth_to_procure_hr,

        -- Cumulative
        EXTRACT(EPOCH FROM (time_procured - time_referred))/3600 AS cumulative_hr,

        -- Completeness Score
        (
            (CASE WHEN time_referred IS NOT NULL THEN 25 ELSE 0 END) +
            (CASE WHEN time_approached IS NOT NULL THEN 25 ELSE 0 END) +
            (CASE WHEN time_authorized IS NOT NULL THEN 25 ELSE 0 END) +
            (CASE WHEN time_procured IS NOT NULL THEN 25 ELSE 0 END)
        ) AS completeness_score

    FROM base;
END;
$$;

SELECT * FROM fn_reconstruct_donor_journey('OPO1');
DROP FUNCTION fn_reconstruct_donor_journey(text)