/*
Q. Given an OPO and a specific calendar date, determine how many authorized donors died on that date,
and summarize the counts at ISO_day, ISO_week, ISO_month, and ISO_year levels.”


Reasoning:

This function transforms raw donor data into actionable operational intelligence, helping an OPO understand:

How many authorized donors they actually had
When those donors died
Whether authorization is consistent
Where performance gaps exist
How trends evolve across days, weeks, months, and years
It’s a foundational analytic building block for any OPO performance system.
*/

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
    WITH base AS (
        SELECT
            dd.patientid,
            dd.time_of_death::date AS death_date,
            ops.time_authorized
        FROM dbo.donor_demographics dd
        JOIN dbo.organ_proc_stage ops
            ON dd.patientid = ops.patientid
        JOIN dbo.opo_hospital oh
            ON dd.hospitalid = oh.hospitalid
        WHERE oh.opo = p_opo
          AND ops.time_authorized IS NOT NULL
          AND dd.time_of_death IS NOT NULL
    )

    -- DAILY
    SELECT
        'ISO_day' AS period_type,
        TO_CHAR(p_date, 'YYYY-MM-DD') AS period_value,
        COUNT(*) AS donor_count
    FROM base
    WHERE death_date = p_date

    UNION ALL

    -- WEEKLY (ISO week)
    SELECT
        'ISO_week' AS period_type,
        TO_CHAR(p_date, 'IYYY-"W"IW') AS period_value,
        COUNT(*) AS donor_count
    FROM base
    WHERE date_trunc('week', death_date) = date_trunc('week', p_date)

    UNION ALL
	----MONTHLY
	SELECT
	'ISO_month' AS period_type, 
	TO_CHAR(p_date, 'YYYY-MM') AS period_value,
	COUNT(*) AS donor_count 
	FROM base 
	WHERE date_trunc('month', death_date) = date_trunc('month', p_date) 
	UNION ALL

    -- YEARLY
    SELECT
        'ISO_yearly' AS period_type,
        EXTRACT(YEAR FROM p_date)::TEXT AS period_value,
        COUNT(*) AS donor_count
    FROM base
    WHERE EXTRACT(YEAR FROM death_date) = EXTRACT(YEAR FROM p_date)

    ORDER BY period_type;
$$;
SELECT * FROM donor_counts_by_opo_date('OPO2', '2031-11-24');
