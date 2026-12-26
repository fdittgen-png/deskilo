-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_refusal_open(p_refusal billing_refusals)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when p_refusal.member_id is null then true
    when p_refusal.kind = 'subscription' then
      p_refusal.period >= t.this_month and public.member_billable_in(p_refusal.member_id, p_refusal.period, 'subscription')
      and not public.billing_month_done(p_refusal.member_id, p_refusal.period, 'subscription')
    when p_refusal.kind = 'usage' then
      p_refusal.period >= t.last_month and public.member_billable_in(p_refusal.member_id, p_refusal.period, 'usage')
      and not public.billing_month_done(p_refusal.member_id, p_refusal.period, 'usage')
    when p_refusal.kind = 'studio_subscription' then
      p_refusal.period >= t.this_month
      and exists (select 1 from public.session_subscriptions s
                   where s.id = p_refusal.subject_id and (s.end_date is null or s.end_date >= to_date(p_refusal.period, 'YYYY-MM'))
                     and (s.state = 'active' or s.state_from > to_date(p_refusal.period, 'YYYY-MM')))
      and not exists (select 1 from public.session_subscription_periods p
                       where p.subscription_id = p_refusal.subject_id and p.period = p_refusal.period)
    when p_refusal.kind = 'room_hire' then
      exists (select 1 from public.session_room_hire_charges c
               where c.workspace_id = p_refusal.workspace_id and c.customer_member_id = p_refusal.subject_id
                 and c.invoice_id is null and c.held_reason is not null
                 and to_char(c.service_date, 'YYYY-MM') = p_refusal.period)
    else exists (select 1 from public.expense_schedules s
                  where s.id = p_refusal.subject_id and s.status = 'active' and s.next_due <= t.today
                    and to_char(s.next_due, 'YYYY-MM') = p_refusal.period)
    end
    from (select d.today, to_char(d.today, 'YYYY-MM') as this_month,
                 to_char(date_trunc('month', d.today) - make_interval(months => 1), 'YYYY-MM') as last_month
            from (select public.workspace_today(p_refusal.workspace_id) as today) d) t
$function$
