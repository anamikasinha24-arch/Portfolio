/*
How does authorization conversion vary across blood groups within each OPO compared to OPO average?
*/

WITH base AS (
    SELECT
        split_part(d.patientid, '_', 1) AS opo,
        d.bloodgroup,
        d.patientid,
        ops.time_authorized
    FROM dbo.donor_demographics d
    LEFT JOIN dbo.organ_proc_stage ops
        ON d.patientid = ops.patientid
),

-- Authorization conversion per OPO × blood group
bloodgroup_stats AS (
    SELECT
        opo,
        bloodgroup,
        COUNT(*) AS total_donors,
        SUM(CASE WHEN time_authorized IS NOT NULL THEN 1 ELSE 0 END) AS authorized_count,
        ROUND(
            SUM(CASE WHEN time_authorized IS NOT NULL THEN 1 ELSE 0 END)::numeric
            / NULLIF(COUNT(*), 0),
        3) AS bloodgroup_auth_rate
    FROM base
    GROUP BY opo, bloodgroup
),

-- OPO‑level authorization average
opo_stats AS (
    SELECT
        opo,
        COUNT(*) AS opo_total_donors,
        SUM(CASE WHEN time_authorized IS NOT NULL THEN 1 ELSE 0 END) AS opo_authorized_count,
        ROUND(
            SUM(CASE WHEN time_authorized IS NOT NULL THEN 1 ELSE 0 END)::numeric
            / NULLIF(COUNT(*), 0),
        3) AS opo_auth_rate
    FROM base
    GROUP BY opo
)

SELECT
    bg.opo,
    bg.bloodgroup,
    bg.total_donors,
    bg.authorized_count,
    bg.bloodgroup_auth_rate,
    o.opo_auth_rate,
    ROUND(bg.bloodgroup_auth_rate - o.opo_auth_rate, 3) AS diff_from_opo,
    CASE
        WHEN bg.bloodgroup_auth_rate > o.opo_auth_rate THEN 'Above OPO Avg'
        WHEN bg.bloodgroup_auth_rate = o.opo_auth_rate THEN 'Equal to OPO Avg'
        ELSE 'Below OPO Avg'
    END AS comparison_flag,
    DENSE_RANK() OVER (
        PARTITION BY bg.opo
        ORDER BY bg.bloodgroup_auth_rate DESC
    ) AS rank_within_opo
FROM bloodgroup_stats bg
JOIN opo_stats o USING (opo)
ORDER BY bg.opo, rank_within_opo;
