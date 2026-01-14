USE mobile_data_sql;

select * from player_login

#Cohort Size by install date
#standardize dates so no hours, minutes, seconds etc from player login
#Note: Synthetic data is small so looks as all cohort by platform/install date is only 1
with installs as (
SELECT Platform, DeviceID, min(DATE_FORMAT(Login_Time, '%Y-%m-%d')) as install_date
from player_login
group by Platform, DeviceID
order by Platform)
select platform, install_date, count(DeviceId) as cohort_size
from installs
group by Platform, install_date


#D1, D7, and D30 Retention
#install_date - CTE to get dates of user install as first user record (min) will be install date (day 0)
#day_difference - CTE calculates integer day difference between install dates on all following installs date records
#dayx_flag - CTE adds flags on user level like a indicator function if user logged-in during that time period
#final query after cte chain aggregates the flags into a single row per install_date/platform, adds retention calculation logic. 
#Note: Synthetic Data only has about 10 days of data so D30 will be zero
with installs as(
select Platform, DeviceID, min(DATE_FORMAT(Login_Time, '%Y-%m-%d')) as install_date
from player_login
group by 1,2),
day_differences as (select i.Platform, i.DeviceID, i.install_date, p.login_time, datediff(p.login_time, i.install_date) as day_difference
from installs i
inner join player_login p on i.DeviceID = p.DeviceID),
dayx_flag as (select *,
case when day_difference = 1 then 1 else 0 end as d1_user_flag,
case when day_difference = 7 then 1 else 0 end as d7_user_flag,
case when day_difference = 30 then 1 else 0 end as d30_user_flag
from day_differences)
select install_date, platform, count(distinct deviceID) as players, sum(d1_user_flag) as d1_users, sum(d7_user_flag) as d7_users, sum(d30_user_flag) as d30_users,
sum(d1_user_flag)/count(distinct deviceID) as d1_retention, sum(d7_user_flag)/count(distinct deviceID) as d7_retention, sum(d30_user_flag)/count(distinct deviceID) as d30_retention
from dayx_flag
group by install_date, platform
order by install_date, platform

#Purchase Conversion, Purchase Rate up to D1, D7, and D30 (D1_Conv, D7_Conv, D30_Conv)
#install_date - CTE gets install date, standardize date
#purchase - CTE calculates days between install date and each purchase if there is one
#user_buyer_flags - CTE uses (ie 0 or 1) to tag if user is a Day x buyer. Using Max limits to only 1 row

with installs as(
SELECT Platform, DeviceID, min(DATE_FORMAT(Login_Time, '%Y-%m-%d')) as install_date
from player_login
group by 1,2),
purchase as (
SELECT i.DeviceID, i.Platform, i.install_date, Date(pp.Purchase_Time) AS purchase_date,
DATEDIFF(Date(pp.purchase_Time), i.install_date) as purchase_date_diff
from installs i 
LEFT JOIN player_purchase pp ON i.DeviceID = pp.DeviceID),
 user_buyer_flags as (select DeviceID, Platform, install_date,
MAX(CASE WHEN purchase_date_diff between 0 and 1 then 1 else 0 end) as d1_buyer,
MAX(CASE WHEN purchase_date_diff between 0 and 7 then 1 else 0 end) as d7_buyer,
MAX(CASE WHEN purchase_date_diff between 0 and 30 then 1 else 0 end) as d30_buyer
FROM purchase
Group by DeviceID, Platform, install_date) 
SELECT install_date, Platform, count(*) as installs,
SUM(d1_buyer)/count(*) as D1_Conv,
SUM(d7_buyer)/count(*) as D7_Conv,
SUM(d30_buyer)/count(*) as D30_Conv
FROM user_buyer_flags
GROUP BY install_date, Platform
ORDER BY install_date, Platform
#the max function finds (0,`1,1) per user and selects as long as they did 1 purchase.

 #MAX(CASE WHEN purchase_date_diff BETWEEN 0 AND 1  THEN 1 ELSE 0 END) AS d1_buyer,
  #  MAX(CASE WHEN purchase_date_diff BETWEEN 0 AND 7  THEN 1 ELSE 0 END) AS d7_buyer,
  #  MAX(CASE WHEN purchase_date_diff BETWEEN 0 AND 30 THEN 1 ELSE 0 END) AS d30_buyer
#  FROM purchase
  #GROUP BY DeviceID, Platform, install_date
  
  #we use max because final query is going to have a indicter, becasue a user could made multiple purchases, 
  #for d7 buyer, we care they at least made one purchase between d0 and d7

#Average Renvenu per user, (ARPU_D1, ARPU_D7, ARPU_D30)
#same query as bullet 3 above
#replaced '1' with 'amount' in case when statement, max -> SUM in user_rev_flag cte
with installs as(
SELECT Platform, DeviceID, min(DATE_FORMAT(Login_Time, '%Y-%m-%d')) as install_date
from player_login
group by 1,2),
purchase as (
SELECT i.DeviceID, i.Platform, i.install_date, Date(pp.Purchase_Time) AS purchase_date,
DATEDIFF(Date(pp.purchase_Time), i.install_date) as purchase_date_diff, pp.Amount
from installs i 
LEFT JOIN player_purchase pp ON i.DeviceID = pp.DeviceID),
 user_rev_flags as (select DeviceID, Platform, install_date,
SUM(CASE WHEN purchase_date_diff between 0 and 1 then Amount else 0 end) as d1_rev,
SUM(CASE WHEN purchase_date_diff between 0 and 7 then Amount else 0 end) as d7_rev,
SUM(CASE WHEN purchase_date_diff between 0 and 30 then Amount else 0 end) as d30_rev
FROM purchase
Group by DeviceID, Platform, install_date) 
SELECT install_date, Platform, count(*) as installs,
SUM(d1_rev)/count(*) as D1_ARPU,
SUM(d7_rev)/count(*) as D7_ARPU,
SUM(d30_rev)/count(*) as D30_ARPU
FROM user_rev_flags
GROUP BY install_date, Platform
ORDER BY install_date, Platform

#Average Revenue per Paying User, (ARPPU_D1, ARPPU_D7, ARPPU_D30)
#Copied query from previous question
#ARPPU = Revenue/#Payers
#Payers = if 0 then make null to avoid possible division by zero (not good)
#CASE WHEN dx_rev > 0 filters out and counts only users who made purchase up to that day x
with installs as(
select Platform, DeviceID, min(DATE_FORMAT(Login_Time, '%Y-%m-%d')) as install_date
from player_login
group by Platform, DeviceID),
purchase as (
select i.DeviceID, i.Platform, i.install_date, Date(pp.Purchase_Time) AS purchase_date,
DATEDIFF(Date(pp.purchase_Time), i.install_date) as purchase_date_diff, pp.Amount
from installs i 
left join player_purchase pp ON i.DeviceID = pp.DeviceID),
 user_rev_flags as (select DeviceID, Platform, install_date,
SUM(CASE WHEN purchase_date_diff between 0 and 1 then Amount else 0 end) as d1_rev,
SUM(CASE WHEN purchase_date_diff between 0 and 7 then Amount else 0 end) as d7_rev,
SUM(CASE WHEN purchase_date_diff between 0 and 30 then Amount else 0 end) as d30_rev
from purchase
group by DeviceID, Platform, install_date) 
select install_date, Platform, count(*) as installs,
SUM(d1_rev) / NULLIF(SUM(CASE WHEN d1_rev  > 0 THEN 1 ELSE 0 END), 0) AS ARPPU_D1,
SUM(d7_rev) / NULLIF(SUM(CASE WHEN d7_rev  > 0 THEN 1 ELSE 0 END), 0) AS ARPPU_D7,
SUM(d30_rev)/ NULLIF(SUM(CASE WHEN d30_rev > 0 THEN 1 ELSE 0 END), 0) AS ARPPU_D30
from user_rev_flags
group by install_date, Platform







#Top 5 Creatives with highest click through rate last 30 days + 90% CI

#First approach is to aggregate all user level data into a clean final aggregate table
#First 3 CTE are aggregated total tables for installs, clicks, impression per day
#Added COALESCE logic to zero out nulls, LEFT JOIN logic -> immediate gut feeling to zero out nulls before it makes calculations wonky  
#added cast(count(*) as float because initially my ctr CI intervals was either 0 or 1, (0, 1)
#creative_last_30_days - CTE to get last 30 days data
#Added comment "#WHERE impression_event_date >= current_date() - interval '30 days'" synthetic data is small so this specific code is not in range of dataset. 
#ci_stats - add ci/stats logic for proportions CI. Add GREATEST and LEAST to get probability between 0,1.
#window_rnk - add in ranking logic, used dense rank in the event of ties. 

with installs_table as 
(SELECT DATE_FORMAT(Install_Time, '%Y-%m-%d') as install_event_date, CreativeID, cast(count(*) as float) as total_installs
FROM Install_Table
GROUP BY DATE_FORMAT(Install_Time, '%Y-%m-%d'), CreativeID),
clicks_table as 
(SELECT DATE_FORMAT(Click_Time, '%Y-%m-%d') as click_event_date, CreativeID, cast(count(*) as float) as total_clicks
FROM Creative_Clicks
GROUP BY DATE_FORMAT(Click_Time, '%Y-%m-%d'), CreativeID),
impressions_table as
(SELECT DATE_FORMAT(Impression_View_Time, '%Y-%m-%d') as impression_event_date, Creative_Type, CreativeID, cast(count(*) as float) as total_impressions
FROM Creative_Impressions
GROUP BY DATE_FORMAT(Impression_View_Time, '%Y-%m-%d'), Creative_Type, CreativeID),
aggregated_table as (
SELECT i.impression_event_date, i.Creative_Type, i.CreativeID, i.total_impressions,
COALESCE(c.total_clicks, 0) as Clicks,
COALESCE(ins.total_installs, 0) as Installs,
Case WHEN i.total_impressions > 0 then ROUND(COALESCE(c.total_clicks,0)/i.total_impressions, 3) ELSE 0
END AS CTR
FROM impressions_table i
LEFT JOIN clicks_table c on i.impression_event_date = c.click_event_date AND i.CreativeID = c.CreativeID
LEFT JOIN Installs_table ins on i.impression_event_date = ins.install_event_date AND i.CreativeID = ins.CreativeID
Order by i.impression_event_date),
#Up to this point, gives agrregated table
 creative_last_30_days AS (
SELECT Creative_Type, CreativeID, SUM(total_impressions) AS last_30_day_impressions, SUM(Clicks) AS last_30_day_click
    FROM aggregated_table
   #WHERE impression_event_date >= current_date() - interval '30 days'
    GROUP BY Creative_Type, CreativeID),
ci_stats as
(SELECT Creative_Type, CreativeID, last_30_day_impressions, last_30_day_click, 
last_30_day_click/last_30_day_impressions as CTR,
GREATEST((last_30_day_click/last_30_day_impressions) - 1.645 * SQRT((last_30_day_click/last_30_day_impressions) * (1 - (last_30_day_click/last_30_day_impressions))/last_30_day_impressions), 0) as lower_ci,
LEAST((last_30_day_click/last_30_day_impressions) + 1.645 * SQRT((last_30_day_click/last_30_day_impressions) * (1 - (last_30_day_click/last_30_day_impressions))/last_30_day_impressions), 1) as upper_ci
FROM creative_last_30_days
WHERE last_30_day_impressions > 0),      
window_rnk as 
(
SELECT Creative_Type, CreativeID, last_30_day_impressions, last_30_day_click, CTR, lower_ci, upper_ci, 
dense_rank() over (partition by creative_type order by ctr desc) as rnk 
from ci_stats
)
SELECT Creative_Type as ad_type,
CreativeID,
last_30_day_impressions as impressions,
last_30_day_click as clicks, 
round(CTR,2) as CTR,
round(lower_ci,2) as ctr_ci_lower,
round(upper_ci,2) as ctr_ci_upper
from window_rnk
where rnk <= 5
order by Creative_Type, CTR desc

#Top 5 Creatives with highest impression per millie (IPM) last 30 days + 90% CI
#Coppied Script from part 1 above
#changing CTR to IPM and remodifying CI formula
with installs_table as 
(SELECT DATE_FORMAT(Install_Time, '%Y-%m-%d') as install_event_date, CreativeID, cast(count(*) as float) as total_installs
FROM Install_Table
GROUP BY DATE_FORMAT(Install_Time, '%Y-%m-%d'), CreativeID),
clicks_table as 
(SELECT DATE_FORMAT(Click_Time, '%Y-%m-%d') as click_event_date, CreativeID, cast(count(*) as float) as total_clicks
FROM Creative_Clicks
GROUP BY DATE_FORMAT(Click_Time, '%Y-%m-%d'), CreativeID),
impressions_table as
(SELECT DATE_FORMAT(Impression_View_Time, '%Y-%m-%d') as impression_event_date, Creative_Type, CreativeID, cast(count(*) as float) as total_impressions
FROM Creative_Impressions
GROUP BY DATE_FORMAT(Impression_View_Time, '%Y-%m-%d'), Creative_Type, CreativeID),
aggregated_table as (
SELECT i.impression_event_date, i.Creative_Type, i.CreativeID, i.total_impressions,
COALESCE(c.total_clicks, 0) as Clicks,
COALESCE(ins.total_installs, 0) as Installs,
Case WHEN i.total_impressions > 0 then ROUND(COALESCE(c.total_clicks,0)/i.total_impressions, 3) ELSE 0
END AS CTR
FROM impressions_table i
LEFT JOIN clicks_table c on i.impression_event_date = c.click_event_date AND i.CreativeID = c.CreativeID
LEFT JOIN Installs_table ins on i.impression_event_date = ins.install_event_date AND i.CreativeID = ins.CreativeID
Order by i.impression_event_date),
 creative_last_30_days AS (
SELECT Creative_Type, CreativeID, SUM(total_impressions) AS last_30_day_impressions, SUM(installs) AS last_30_day_installs
    FROM aggregated_table
   #WHERE impression_event_date >= current_date() - interval '30 days'
    GROUP BY Creative_Type, CreativeID),
ci_stats as
(SELECT Creative_Type, CreativeID, last_30_day_impressions, last_30_day_installs, 
1000*(last_30_day_installs/last_30_day_impressions) as IPM,
1000*GREATEST((last_30_day_installs/last_30_day_impressions) - 1.645 * SQRT((last_30_day_installs/last_30_day_impressions) * (1 - (last_30_day_installs/last_30_day_impressions))/last_30_day_impressions), 0) as lower_ci,
1000*LEAST((last_30_day_installs/last_30_day_impressions) + 1.645 * SQRT((last_30_day_installs/last_30_day_impressions) * (1 - (last_30_day_installs/last_30_day_impressions))/last_30_day_impressions), 1) as upper_ci
FROM creative_last_30_days
WHERE last_30_day_impressions > 0),      
window_rnk as 
(
SELECT Creative_Type, CreativeID, last_30_day_impressions, last_30_day_installs, IPM, lower_ci, upper_ci, 
dense_rank() over (partition by creative_type order by IPM desc) as rnk 
from ci_stats
)
SELECT Creative_Type as ad_type,
CreativeID,
last_30_day_impressions as impressions,
last_30_day_installs as installs, 
round(IPM,2) as IPM,
round(lower_ci,2) as ipm_ci_lower,
round(upper_ci,2) as ipm_ci_upper
from window_rnk
where rnk <= 5
order by Creative_Type, IPM desc


#Identifying Organic Users from Paid marketing users. 
#answer will show up as 0 due to synthetic data query was ran on originally
with last_30_day_installs as (
select DeviceID
from Install_Table
),
last_30_day_impression as (
select DeviceID
from Creative_Impressions
),
last_30_day_clicked as(
select DeviceID
from Creative_Clicks),

paid_attributed_users as (
select DeviceID
from last_30_day_impression
union
select DeviceID
from last_30_day_clicked
)
Select count(*) AS organic_installs
from last_30_day_installs i 
left join paid_attributed_users p 
ON i.DeviceID = p.DeviceID
WHERE p.DeviceID is NULL

#will get 2 columns with device id, one from all install tables, and one from all paid attributed users
#left join and then filtering in null will count users who installed but saw no impression or click

