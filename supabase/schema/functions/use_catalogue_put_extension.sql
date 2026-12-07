-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_put_extension(x quota_extensions)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_from date := to_date(x.period || '-01', 'YYYY-MM-DD');
  v_kind text := case when x.event_id is null then 'package' else 'granted' end;
begin
  perform public.use_catalogue_put_holding(x.workspace_id, x.member_id,
    public.use_catalogue_put_product(x.workspace_id, jsonb_build_object('table', 'quota_extensions', 'id', v_kind),
      jsonb_build_object('kind', 'session_pass', 'name', v_kind, 'unit', 'half_day', 'sessions', 1000, 'active', false,
        'validity_rule', 'calendar_month')),
    jsonb_build_object('table', 'quota_extensions', 'id', x.id::text),
    x.half_days, v_from, (v_from + interval '1 month' - interval '1 day')::date);
end
$function$
