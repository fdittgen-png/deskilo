-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one key more in the finance summary of months that are over; an app of the last release does not read it)
--
-- A month that still runs is compared with the same days of the month before, not with the whole of it. The finance summary of
-- months that are over says for that what was invoiced, credited and collected in them until the day and hour that is now, as many
-- months earlier. Where most of it falls on a few days of the month such a comparison only says whether those days have been; for
-- this the answer holds the sum of the strongest days, and how many they are is a setting. The figures themselves do not change.

-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('kpi.few_days', 'int', '3'::jsonb, 1, 10, 'days', 'kpi', array['platform', 'workspace'], 'workspaceSettings', null, true, null, 'decided 1 Jan 2027: the day of the monthly run, and two more', 'When more than half of a month falls on this many days or fewer, a running month is shown beside the amount of the month before, without a percentage.')
on conflict (key) do nothing;
-- END GENERATED SEED

create or replace function public.kpi_same_days(p_workspace_id uuid, p_from text, p_to text, p_timezone text)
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
$function$;
revoke execute on function public.kpi_same_days(uuid, text, text, text) from public, anon, authenticated, service_role;
comment on function public.kpi_same_days(uuid, text, text, text) is
  'For the finance summary of months that are over: what was invoiced and collected in them until the present day and hour, one such period or one year earlier; and the sum of the days on which most was. Nothing for other months.';

-- The summary itself stays what it is, under a name of its own: it checks who asks and which months, and is called first. What the
-- app reads adds the same days to its answer.
alter function public.kpi_finance_summary(uuid, text, text) rename to kpi_finance_months;
revoke execute on function public.kpi_finance_months(uuid, text, text) from public, anon, authenticated, service_role;
comment on function public.kpi_finance_months(uuid, text, text) is
  'What was invoiced, credited and collected in the asked months, for who may read the finances. Called by kpi_finance_summary.';
create function public.kpi_finance_summary(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  -- whoever may not read them, or nobody, is refused there
  v_months jsonb := public.kpi_finance_months(p_workspace_id, p_from, p_to);
begin
  if auth.uid() is null then return v_months; end if;
  return v_months || public.kpi_same_days(p_workspace_id, p_from, p_to, v_months ->> 'timezone');
end
$function$;
revoke execute on function public.kpi_finance_summary(uuid, text, text) from public, anon;
grant execute on function public.kpi_finance_summary(uuid, text, text) to authenticated;
comment on function public.kpi_finance_summary(uuid, text, text) is
  'The finance summary of the asked months (kpi_finance_months), and for months that are over what was in them until the same day and hour.';

select public.set_deskilo_schema_version(1584);
