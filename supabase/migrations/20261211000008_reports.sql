-- =============================================================================
-- TripMate · 008 · Reports and analytics
--
-- All views use security_invoker, so the RLS policies of the underlying tables
-- apply: a user only ever sees figures for trips they belong (or belonged) to.
-- =============================================================================

-- Expense summary and budget comparison per trip.
create view public.trip_expense_summary
with (security_invoker = true)
as
select
  t.id                                                   as trip_id,
  t.currency,
  t.budget,
  coalesce(e.expense_count, 0)::integer                  as expense_count,
  coalesce(e.total_spent, 0)::numeric(12, 2)             as total_spent,
  coalesce(a.planned_cost, 0)::numeric(12, 2)            as planned_cost,
  (t.budget - coalesce(e.total_spent, 0))::numeric(12, 2) as budget_remaining,
  case when t.budget > 0
       then round(coalesce(e.total_spent, 0) * 100 / t.budget, 1) end as budget_used_pct,
  (t.budget > 0 and coalesce(e.total_spent, 0) > t.budget) as over_budget,
  e.first_expense_date,
  e.last_expense_date
from public.trips t
left join lateral (
  select count(*) as expense_count, sum(x.amount) as total_spent,
         min(x.expense_date) as first_expense_date, max(x.expense_date) as last_expense_date
  from public.expenses x where x.trip_id = t.id) e on true
left join lateral (
  select sum(ia.estimated_cost) as planned_cost
  from public.itinerary_activities ia where ia.trip_id = t.id) a on true
where private.is_or_was_trip_member(t.id);

-- Category-wise totals per trip.
create view public.trip_category_totals
with (security_invoker = true)
as
select
  e.trip_id,
  e.category,
  count(*)::integer                     as expense_count,
  sum(e.amount)::numeric(12, 2)         as total,
  round(sum(e.amount) * 100 / nullif(sum(sum(e.amount)) over (partition by e.trip_id), 0), 1)
                                        as pct_of_trip
from public.expenses e
group by e.trip_id, e.category;

-- Member-wise contribution per trip (what each paid vs their share).
create view public.trip_member_contributions
with (security_invoker = true)
as
select
  b.trip_id,
  b.user_id,
  b.member_status,
  b.paid,
  b.share,
  b.net,
  round(b.paid * 100 / nullif(sum(b.paid) over (partition by b.trip_id), 0), 1) as pct_of_paid
from public.trip_member_balances b;

-- Daily spending per trip (for bar charts).
create view public.trip_daily_spending
with (security_invoker = true)
as
select e.trip_id, e.expense_date, count(*)::integer as expense_count,
       sum(e.amount)::numeric(12, 2) as total
from public.expenses e
group by e.trip_id, e.expense_date;

-- The caller's own spending by month across all trips (their share, and
-- what they paid).
create view public.my_monthly_spending
with (security_invoker = true)
as
select
  date_trunc('month', e.expense_date)::date as month,
  e.currency,
  sum(s.share_amount)::numeric(12, 2)       as my_share,
  sum(case when e.paid_by = s.user_id then e.amount else 0 end)::numeric(12, 2) as i_paid
from public.expense_splits s
join public.expenses e on e.id = s.expense_id
where s.user_id = auth.uid()
group by 1, 2;

-- Summary for the Expenses tab / Balances screen: across all of the caller's
-- trips, how much they owe, are owed, and how many payments wait on them.
create or replace function public.my_money_summary()
returns table (
  total_paid         numeric,
  total_share        numeric,
  owed_to_me         numeric,
  i_owe              numeric,
  settled_amount     numeric,
  pending_to_confirm integer)
language sql
stable
security invoker
set search_path = ''
as $$
  select
    coalesce(sum(b.paid), 0)::numeric(12, 2),
    coalesce(sum(b.share), 0)::numeric(12, 2),
    coalesce(sum(greatest(b.net, 0)), 0)::numeric(12, 2),
    coalesce(sum(greatest(-b.net, 0)), 0)::numeric(12, 2),
    coalesce((select sum(s.amount) from public.settlements s
              where s.status = 'confirmed'
                and (s.from_user_id = auth.uid() or s.to_user_id = auth.uid())), 0)::numeric(12, 2),
    (select count(*)::integer from public.settlements s
      where s.status = 'pending' and s.to_user_id = auth.uid())
  from public.trip_member_balances b
  where b.user_id = auth.uid();
$$;

-- System-wide figures for the admin console. Only for system admins.
create or replace function public.admin_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not coalesce((select is_system_admin from public.profiles where id = auth.uid()), false) then
    raise exception 'Not allowed' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'users',               (select count(*) from public.profiles),
    'trips',               (select count(*) from public.trips),
    'active_trips',        (select count(*) from public.trips
                            where cancelled_at is null and archived_at is null
                              and current_date between start_date and end_date),
    'expenses',            (select count(*) from public.expenses),
    'expense_total',       (select coalesce(sum(amount), 0) from public.expenses),
    'settlements',         (select count(*) from public.settlements),
    'pending_requests',    (select count(*) from public.trip_join_requests where status = 'pending'),
    'pending_invitations', (select count(*) from public.trip_invitations where status = 'pending'));
end;
$$;
