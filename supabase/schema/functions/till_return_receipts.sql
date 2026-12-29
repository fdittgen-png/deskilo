-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_return_receipts(p_workspace_id uuid, p_from date, p_to date)
 RETURNS TABLE(id uuid, kind text, number text, currency text, day date, total_minor bigint, sale_id uuid, subject_id uuid, site_id uuid, till_name text, day_open boolean, left_out boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with ws as (
    select w.id, coalesce(nullif(w.timezone, ''), 'UTC') as tz, upper(w.currency_code) as currency, upper(btrim(coalesce(w.country_code, ''))) = 'US' as states
      from public.workspaces w where w.id = p_workspace_id
  ), shut as materialized (
    select d.period_start, d.period_end from public.vat_declarations d
     where d.workspace_id = p_workspace_id and d.till_left_out and d.status = 'filed'
  )
  select r.id, r.kind, r.number, r.currency, y.day, r.total_minor, coalesce(r.corrects_receipt_id, r.id), coalesce(r.financial_subject_id, o.financial_subject_id),
         t.site_id, t.name, s.id is not null and s.day_close_id is null,
         ws.states or upper(r.currency) <> ws.currency or exists (select 1 from shut where y.day between shut.period_start and shut.period_end)
    from ws
    join public.counter_receipts r on r.workspace_id = ws.id and r.state = 'finalized' and r.kind in ('sale', 'correction')
     and r.finalized_at >= p_from::timestamp at time zone ws.tz and r.finalized_at < (p_to + 1)::timestamp at time zone ws.tz
    left join public.counter_receipts o on o.workspace_id = r.workspace_id and o.id = r.corrects_receipt_id
    left join public.counter_till_sessions s on s.workspace_id = r.workspace_id and s.id = coalesce(r.till_session_id, o.till_session_id)
    left join public.counter_tills t on t.workspace_id = r.workspace_id and t.id = s.till_id
    cross join lateral (select (r.finalized_at at time zone ws.tz)::date as day) y;
$function$
