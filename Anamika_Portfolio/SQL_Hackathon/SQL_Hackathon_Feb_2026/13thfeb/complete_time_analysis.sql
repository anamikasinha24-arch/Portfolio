SELECT
    split_part(ops.patientid, '_', 1) AS opo_code,

    /* -------------------------
       1. Funnel Counts
       ------------------------- */
    COUNT(*) AS total_referrals,

    SUM(CASE WHEN time_approached IS NOT NULL THEN 1 ELSE 0 END) AS approached_count,
    SUM(CASE WHEN time_authorized IS NOT NULL THEN 1 ELSE 0 END) AS authorized_count,
    SUM(CASE WHEN time_procured   IS NOT NULL THEN 1 ELSE 0 END) AS procured_count,

    /* -------------------------
       2. Funnel Rates
       ------------------------- */
    ROUND(
        SUM(CASE WHEN time_approached IS NOT NULL THEN 1 ELSE 0 END)::numeric
        / NULLIF(COUNT(*), 0), 2
    ) AS approach_rate,

    ROUND(
        SUM(CASE WHEN time_authorized IS NOT NULL THEN 1 ELSE 0 END)::numeric
        / NULLIF(SUM(CASE WHEN time_approached IS NOT NULL THEN 1 ELSE 0 END), 0), 2
    ) AS authorization_rate,

    ROUND(
        SUM(CASE WHEN time_procured IS NOT NULL THEN 1 ELSE 0 END)::numeric
        / NULLIF(SUM(CASE WHEN time_authorized IS NOT NULL THEN 1 ELSE 0 END), 0), 2
    ) AS procurement_conversion_rate,

    /* -------------------------
       3. Median Stage Timings
       ------------------------- */
    PERCENTILE_CONT(0.5) WITHIN GROUP (
        ORDER BY (time_approached - time_referred)
    ) AS median_referral_to_approach,

    PERCENTILE_CONT(0.5) WITHIN GROUP (
        ORDER BY (time_authorized - time_approached)
    ) AS median_approach_to_authorization,

    PERCENTILE_CONT(0.5) WITHIN GROUP (
        ORDER BY (time_procured - time_authorized)
    ) AS median_authorization_to_procurement,

    PERCENTILE_CONT(0.5) WITHIN GROUP (
        ORDER BY (time_procured - time_referred)
    ) AS median_referral_to_procurement

FROM dbo.organ_proc_stage ops
WHERE time_referred IS NOT NULL
GROUP BY opo_code
ORDER BY opo_code;
