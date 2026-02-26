
--calculating actual death count per opo per year 
select o.opo, extract(year from dd.time_of_death) as death_year,count(dd.patientid)
from dbo.opo_hospital o
join dbo.donor_demographics dd
on dd.hospitalid = o.hospitalid
where dd.time_of_death is not null
group by o.opo,death_year
order by  o.opo,death_year


----calculating the gap between calculated and actual

--=====================================
select cd.opo,cd.year,cd.calc_deaths, dd.referral_year,count(dd.patientid) as referal_count,
(cd.calc_deaths - count(dd.patientid)) as gap,
case 
	when count(dd.patientid) < cd.calc_deaths 
		then 'Less referrals than calc_deaths' 
	when count(dd.patientid) > cd.calc_deaths 
		then 'More referrals than calc_deaths' 
	else 'Equal' end as status
from public.calc_deaths cd
left join dbo.donor_demographics dd
on cd.year = dd. referral_year
group by cd.opo,cd.year,cd.calc_deaths,dd.referral_year
order by cd.opo,cd.year;

--------------------
--Which mechanisms of death have significantly longer evaluation-to-authorization delays (above OPO median)?