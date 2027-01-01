-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_same_days(p_workspace_id uuid, p_from text, p_to text, p_timezone text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_now timestamp := public.business_now(p_workspace_id) at time zone p_timezone;
  v_first date := to_date(p_from, 'YYYY-MM');
  v_after date := (to_date(p_to, 'YYYY-MM') + make_interval(months => 1))::date;
  -- how many months the figure holds, and how many lie between its last month and the present one
  v_months int := (extract(year from v_after) * 12 + extract(month from v_after) - extract(year from v_first) * 12 - extract(month from v_first))::int;
  v_since int := (extract(year from v_now) * 12 + extract(month from v_now) - extract(year from v_after) * 12 - extract(month from v_after))::int + 1;
  v_back int;
  v_until timestamptz;
  v_days int;
  v_out jsonb;
begin
  if v_since < 1 then return '{}'::jsonb; end if;
  -- months, quarters and years are compared with the period before and with the one a year earlier: no other is asked for
  v_back := v_months * ceil(v_since::numeric / v_months)::int;
  if v_back <> v_months and v_back <> 12 then return '{}'::jsonb; end if;
  v_until := (v_now - make_interval(months => v_back)) at time zone p_timezone;
  v_days := (public.setting_value(p_workspace_id, 'kpi.few_days') #>> '{}')::int;
  with invoiced as materialized (
    select i.total_cents::bigint as minor, i.issued_at, (i.issued_at at time zone p_timezone)::date as day
      from public.invoiced_in(p_workspace_id, p_from, p_to) i),
  collected as materialized (
    select mp.amount_cents::bigint as minor, mp.matched_at, (mp.matched_at at time zone p_timezone)::date as day
      from public.invoice_match_payments mp
     where mp.workspace_id = p_workspace_id
       and mp.matched_at >= v_first::timestamp at time zone p_timezone and mp.matched_at < v_after::timestamp at time zone p_timezone)
  select jsonb_build_object(
    'until', v_until,
    'invoiced_minor', (select coalesce(sum(minor) filter (where minor > 0 and issued_at < v_until), 0)::text from invoiced),
    'credit_notes_minor', (select coalesce(-sum(minor) filter (where minor < 0 and issued_at < v_until), 0)::text from invoiced),
    'collected_minor', (select coalesce(sum(minor) filter (where matched_at < v_until), 0)::text from collected),
    'few_days_invoiced_minor', (select coalesce(sum(minor), 0)::text
       from (select sum(minor) as minor from invoiced where minor > 0 group by day order by 1 desc limit v_days) d),
    'few_days_collected_minor', (select coalesce(sum(minor), 0)::text
       from (select sum(minor) as minor from collected group by day order by 1 desc limit v_days) d))
    into v_out;
  return jsonb_build_object('same_days', v_out);
end
$function$
