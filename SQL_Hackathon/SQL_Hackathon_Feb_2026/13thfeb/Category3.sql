/*Q.1 .Given an OPO and a specific calendar date, determine how many authorized donors died on that date,
and summarize the counts at ISO_day,
ISO_week, ISO_month, and ISO_year levels.”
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
		 LEFT JOIN dbo.opo_hospital oh
            ON dd.hospitalid = oh.hospitalid

       LEFT JOIN dbo.organ_proc_stage ops
            ON dd.patientid = ops.patientid
     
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
---------------------------------------------------------------------
---Q2. Generate an event trigger which tracks of every status  change in donar stage

CREATE OR REPLACE FUNCTION fn_log_donor_events()
RETURNS trigger AS $$
BEGIN
    -- 1. New referral (INSERT)
    IF TG_OP = 'INSERT' THEN
        INSERT INTO donor_event_log(patientid, event_name, current_status)
        VALUES (NEW.patientid, 'referred', 'referred');
    END IF;

    -- 2. Approach event
    IF NEW.time_approached IS NOT NULL AND OLD.time_approached IS NULL THEN
        INSERT INTO donor_event_log(patientid, event_name, current_status, event_time)
        VALUES (NEW.patientid, 'approached', 'approached', NEW.time_approached);
    END IF;

    -- 3. Authorization event
    IF NEW.time_authorized IS NOT NULL AND OLD.time_authorized IS NULL THEN
        INSERT INTO donor_event_log(patientid, event_name, current_status, event_time)
        VALUES (NEW.patientid, 'authorized', 'authorized', NEW.time_authorized);
    END IF;

    -- 4. Procurement event
    IF NEW.time_procured IS NOT NULL AND OLD.time_procured IS NULL THEN
        INSERT INTO donor_event_log(patientid, event_name, current_status, event_time)
        VALUES (NEW.patientid, 'procured', 'procured', NEW.time_procured);
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

--Create the Trigger on the organ_proc_stage Table
--This trigger fires on both INSERT and UPDATE.
CREATE OR REPLACE FUNCTION fn_log_donor_events()
RETURNS trigger AS $$
BEGIN
    -- 1. New referral (INSERT)
    IF TG_OP = 'INSERT' THEN
        INSERT INTO donor_event_log(patientid, event_name, current_status)
        VALUES (NEW.patientid, 'referred', 'referred');
    END IF;

    -- 2. Approach event
    IF NEW.time_approached IS NOT NULL AND OLD.time_approached IS NULL THEN
        INSERT INTO donor_event_log(patientid, event_name, current_status, event_time)
        VALUES (NEW.patientid, 'approached', 'approached', NEW.time_approached);
    END IF;

    -- 3. Authorization event
    IF NEW.time_authorized IS NOT NULL AND OLD.time_authorized IS NULL THEN
        INSERT INTO donor_event_log(patientid, event_name, current_status, event_time)
        VALUES (NEW.patientid, 'authorized', 'authorized', NEW.time_authorized);
    END IF;

    -- 4. Procurement event
    IF NEW.time_procured IS NOT NULL AND OLD.time_procured IS NULL THEN
        INSERT INTO donor_event_log(patientid, event_name, current_status, event_time)
        VALUES (NEW.patientid, 'procured', 'procured', NEW.time_procured);
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

--Create the Trigger on the organ_proc_stage Table
--This trigger fires on both INSERT and UPDATE.
CREATE TRIGGER trg_log_donor_events
AFTER INSERT OR UPDATE ON dbo.organ_proc_stage
FOR EACH ROW
EXECUTE FUNCTION fn_log_donor_events();

INSERT INTO dbo.organ_proc_stage(patientid, time_referred)
VALUES (12345, now());

select * from dbo.donor_demographics;
INSERT INTO dbo.donor_demographics(patientid, age, gender, hospitalid)
VALUES ('OPO1_P12345', 45, 'M', 'OPO1_H1793');

INSERT INTO dbo.organ_proc_stage(patientid, time_referred)
VALUES ('OPO1_P12345', now());

-------------------------------------------

--Q3.. A UDF takes input as op and year, and gives you  complete summary as donar count, gender, DCD,DBD, organ procured count
--drop function fn_opo_summary(text, integer);
create or replace function fn_opo_summary(
		in_opo text,
		in_year integer
) returns table(
	
	opo_name text,
	year integer,
	gender text,
	donar_type text,
	referred_count integer,
	procured_count integer
	
	)
	language sql
as $$
select oh.opo,
	dd.referral_year AS year,
	case
		when dd.gender ='M' then 'Male'
		when dd.gender ='F' then 'Female'
		else 'Unknown'
	end as gender,

	 CASE
        WHEN dd.time_asystole IS NOT NULL THEN 'DCD'
        WHEN dd.time_brain_death IS NOT NULL THEN 'DBD'
        ELSE 'Unknown'
    END AS donor_type,
	
	count(dd.patientid),
	
	SUM(CASE WHEN dd.procured_year IS NOT NULL THEN 1 ELSE 0 END) AS procured_count

	from dbo.donor_demographics dd
	left join dbo.opo_hospital oh
	on dd.hospitalid = oh.hospitalid
	where oh.opo=in_opo and dd.referral_year =in_year
	group by oh.opo,year,gender,donor_type
	order by oh.opo,year
	
$$

SELECT * FROM fn_opo_summary('OPO1', 2018)
union all ---optional to union more records based on the need
SELECT * FROM fn_opo_summary('OPO2', 2018)
;
----------------------------------------
/*
Q.4 .This analysis reconstructs each donor’s actual workflow timeline and compares it to the ideal
Referral → Approach → Authorization → Procurement sequence, identifying missing stages, out‑of‑order
 events, and time taken in  intervals to evaluate the completeness and integrity of the donor pathway.

*/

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
        round(EXTRACT(EPOCH FROM (time_approached - time_referred))/3600,2) AS referral_to_approach_hr,
        round(EXTRACT(EPOCH FROM (time_authorized - time_approached))/3600,2) AS approach_to_auth_hr,
        round(EXTRACT(EPOCH FROM (time_procured - time_authorized))/3600,2) AS auth_to_procure_hr,

        -- Cumulative
        round(EXTRACT(EPOCH FROM (time_procured - time_referred))/3600,2) AS cumulative_hr,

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



