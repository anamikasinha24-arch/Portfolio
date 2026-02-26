--checking data
select * from public.calc_deaths
select * from public.referrals
--table audit
SELECT column_name, data_type 
FROM information_schema.columns 
WHERE table_name = 'referrals'
ORDER BY ordinal_position;

---creating patient table
CREATE TABLE patient AS
(SELECT patientid,age,gender,race,heightin,weightkg,abo_bloodtype,abo_rh
FROM referrals
);
----updating columns datatype
select * from patient;

ALTER TABLE patient
ALTER COLUMN "patientid" TYPE varchar(30) USING "patientid"::varchar(30);


-----updating gender column
ALTER TABLE patient
ALTER COLUMN "gender" TYPE varchar(20) USING "gender"::varchar(20);

---set M/F to Male/Female
update patient
set  gender=
	case 
		when gender ='M' then 'Male'
		when gender ='F' then 'Female'
		else gender
	end;
select * from patient;
select distinct gender from patient;

---updating datatype of race
ALTER TABLE patient
ALTER COLUMN "race" TYPE varchar(50) USING "race"::varchar(50);
select distinct race from patient;

update patient
set race = 
case
	when race ='Black / African American' then 'African American'
	when race ='Other / Unknown' then 'Other'
	when race = 'White / Caucasian' then 'Caucasian'
	else race
	end;

---alter height column
ALTER TABLE patient
alter COLUMN heightin TYPE NUMERIC(10,2)
USING ROUND(heightin::NUMERIC, 2);

alter table patient
rename column heightin to height_in_inches;
select * from death_details;
select * from patient


select patientid, time_brain_death,time_asystole,brain_death,cause_of_death_opo,cause_of_death_unos,mechanism_of_death from referrals
where cause_of_death_unos is not null
and cause_of_death_opo is not null;

---alter weight column
alter table patient
rename column weightkg to weight_in_kg;

alter table patient
alter column weight_in_kg type numeric(10,2)
using round(weight_in_kg:: numeric,2);


----adding new column blood group to patient
alter table patient 
add column blood_group varchar(20);

---set the blod group value
select distinct(abo_rh) from patient;
update patient
set abo_rh=
case
	when trim(abo_rh) ='Positive' then '+'
	when trim(abo_rh) ='Negative' then '-'
	else abo_rh
end;
select distinct(abo_rh)  from patient;

update patient
set blood_group =( abo_bloodtype||abo_rh );
select * from patient where blood_group is not null;
select distinct blood_group from patient

select * from patient where abo_bloodtype is null;
drop table patient

select patientid,age,gender,race,heightin,weightkg,abo_bloodtype,abo_rh,approached,authorized,procured,transplanted from referrals;




--checking yongest and oldest patient in opos and total count
SELECT opo, count(patientid),min(age) as youngest_patient, max(age) as oldest_patient  from referrals group by opo;

--create table deathcause_of_death_unos
create table death_details as (select patientid,hospitalid,brain_death,cause_of_death_opo,mechanism_of_death,circumstances_of_death,time_asystole,time_brain_death
from referrals);
drop table death_details

select * from death_details;
select distinct mechanism_of_death from death_details;
select distinct circumstances_of_death from death_details;
select distinct cause_of_death_opo from death_details;

---altering the table and adding time_of_death
ALTER TABLE death_details
ADD COLUMN time_of_death text;

UPDATE death_details
SET time_of_death = COALESCE(time_asystole, time_brain_death);

alter table death_details 
drop column time_brain_death;
alter table death_details 
drop column time_asystole;

select * from death_details where time_of_death is null;

---checking all tables in schema
SELECT table_name
FROM information_schema.tables
WHERE table_schema = 'public';

select * from calc_deaths;
--checking any duplicacy in dataset
select count(patientid) from referrals group by patientid ;

--is any patient id is null
select * from referrals where patientid is null;



select distinct race from referrals;
select * from patient where blood_group is not null
select distinct weight_in_kg from patient order by weight_in_kg desc;
select count(*) from patient where weight_in_kg>900
