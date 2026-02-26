--Q.1 calculating the gap between calculated and actual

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
