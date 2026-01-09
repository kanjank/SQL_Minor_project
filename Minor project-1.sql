-- SQL MINOR PROJECT 

-- A SaaS company CloudTrack provides a productivity tool for businesses.
-- Users sign up, subscribe to plans, and generate usage events.
-- The analytics team wants to:
-- Understand user engagement

-- Track subscription performance
-- Detect churn risk
-- Identify high-value customers
-- Clean and prepare data for reporting


-- DATA CLEANING & MANIPULATION TASKS
 
select * from sales;
select * from subscriptions;
select * from usage_logs;
select * from users;

-- Task A: Fill missing city as 'Unknown'
update users set city='Unknown' where city is null;

-- Task B: Mark users as Churned if subscription ended
UPDATE users u JOIN subscriptions s ON u.user_id = s.user_id
SET u.account_status = 'Churned'
where s.end_date is not null;

--  Task C: Delete usage logs with zero or NULL duration
delete from usage_logs where duration_minutes=0 or duration_minutes is null;

-- Task D: Add derived column for engagement level
-- Task E: Populate engagement level based on usage
alter table usage_logs
add column engagement_level varchar(50);

update usage_logs set engagement_level=
case
	when duration_minutes >= 40 then "High"
    when duration_minutes >= 20 then "Medium"
    else "Low"
end;
 


-- ANALYTICAL TASKS
-- Task 1
-- Identify users whose total usage time is higher than the platform average.
select u.user_id,u.user_name,sum(duration_minutes) as total_duration
from users u join usage_logs l on u.user_id=l.user_id
group by u.user_id,u.user_name having total_duration > (
select avg(mint) from (
select sum(duration_minutes) as mint from usage_logs group by user_id) t
);

-- Task 2
-- Show each user’s activity log along with time spent in the previous activity.
select *,
lag(duration_minutes) over (partition by user_id order by log_id) as prev_activity
from usage_logs;


-- Task 3
-- Find subscription plans that generate above-average revenue per user.
select plan_type from subscriptions group by plan_type 
having avg(monthly_fee) > (select avg(monthly_fee) from subscriptions);

    
-- Task 4
-- List users whose most recent activity duration is higher than their historical average.
with cte as (
select user_id, activity_date,activity_type,duration_minutes,
avg(duration_minutes) over (partition by user_id) as av,
row_number() over (partition by user_id order by activity_date desc) as rn
from usage_logs)
select * from cte where rn=1
and duration_minutes>av;

-- Task 5
-- Determine cities where users show higher engagement despite lower subscription fees.
WITH city_metrics AS (
    SELECT
        u.city,
        AVG(l.duration_minutes) AS avg_engagement,
        AVG(s.monthly_fee) AS avg_fee
    FROM users u
    JOIN usage_logs l 
        ON u.user_id = l.user_id
    JOIN subscriptions s 
        ON u.user_id = s.user_id
    GROUP BY u.city
),
platform_avg AS (
    SELECT
        AVG(avg_engagement) AS platform_avg_engagement,
        AVG(avg_fee) AS platform_avg_fee
    FROM city_metrics
)
SELECT
    c.city
FROM city_metrics c
JOIN platform_avg p
    ON 1 = 1
WHERE c.avg_engagement > p.platform_avg_engagement
  AND c.avg_fee < p.platform_avg_fee;


-- Task 6
-- Rank users based on total usage time.
with cte as (
select user_id, sum(duration_minutes) as total
from usage_logs
group by user_id)
 select *,dense_rank() over (order by total desc) as drnk from cte ;


-- Task 7
-- Find users who signed up but never generated any usage.
select u.user_id,l.* from users u left join usage_logs l
on u.user_id=l.user_id
where l.user_id is null;

-- Task 8
-- For each plan type, calculate the percentage contribution of each user to plan revenue.?
select user_id,plan_type,monthly_fee,
sum(monthly_fee) over (partition by plan_type) as plan_revenue,
(monthly_fee/sum(monthly_fee) over (partition by plan_type)*100) as percent_contribution_user
from subscriptions;

-- Task 9
-- Identify users at risk of churn (low usage + failed payment).
select u.user_id from usage_logs u join subscriptions s 
on u.user_id=s.user_id
where engagement_level='Low' and payment_status='Failed';

with cte as (
select user_id,sum(duration_minutes) as total from usage_logs
group by user_id
having sum(duration_minutes) < (
select avg(s) from (
select sum(duration_minutes) as s from usage_logs group by user_id) t
))
select * from subscriptions s join cte 
on s.user_id=cte.user_id
where s.payment_status='Failed';

-- Task 10
-- Build a report-ready table showing:
-- city, total users,average usage,total revenue, ordered by revenue.
SELECT 
    u.city,
    COUNT(DISTINCT u.user_id) AS total_users,
    AVG(l.duration_minutes) AS average_usage,
    SUM(DISTINCT s.monthly_fee) AS total_revenue
FROM users u
LEFT JOIN usage_logs l
    ON u.user_id = l.user_id
LEFT JOIN subscriptions s
    ON u.user_id = s.user_id
GROUP BY u.city
ORDER BY total_revenue DESC;