-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_open_charge_period(p_member_id uuid, p_period text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive months(first) as (
    select to_date(p_period || '-01', 'YYYY-MM-DD') where p_period ~ '^[0-9]{4}-(0[1-9]|1[0-2])$'
    union all
    select (m.first + make_interval(months => 1))::date from months m
     where exists (select 1 from public.invoices i
                    where i.member_id = p_member_id and i.period = to_char(m.first, 'YYYY-MM')
                      and i.kind in ('usage', 'full') and i.voided_at is null
                      and position(i.id::text in coalesce(current_setting('deskilo.invoice_unseen', true), '')) = 0)
  ), open_month as (select to_char(max(first), 'YYYY-MM') as period from months)
  select case when o.period is null or o.period = p_period then p_period
              when public.member_billable_in(p_member_id, o.period, 'usage') then o.period
              else p_period end
    from open_month o
$function$
