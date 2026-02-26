
---creating triger log table as donar_event_log
CREATE TABLE donor_event_log (
    log_id       SERIAL PRIMARY KEY,
    patientid    TEXT NOT NULL,
    event_name   TEXT NOT NULL,
    event_time   TIMESTAMP NOT NULL DEFAULT now(),
    current_status TEXT NOT NULL,
    created_at   TIMESTAMP NOT NULL DEFAULT now()
);

--changing datatype of patientid
ALTER TABLE donor_event_log
ALTER COLUMN patientid TYPE text
USING patientid::text;

--creating trigger function
/*
Logic inside the function:
If a new row is inserted → log referral

If time_approached changed from NULL → log approach

If time_authorized changed from NULL → log authorization

If time_procured changed from NULL → log procurement */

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

select * from donor_event_log;