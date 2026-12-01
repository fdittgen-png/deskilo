-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.app_availability_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated() or not public.is_platform_owner() then
    perform public.refuse('DKN01', null, 'only the platform owner reads app availability');
  end if;
  return jsonb_build_object(
    'promised', to_jsonb(public.app_promised_channels()),
    'window_days', public.setting_value(null, 'apps.support_window_days'),
    'today', public.platform_today(),
    'receipts', coalesce((
      select jsonb_agg(jsonb_build_object(
               'id', r.id, 'number', r.compatibility_number, 'channel', r.channel,
               'since', r.available_since, 'evidence', r.evidence, 'corrects', r.corrects_id,
               'recorded', r.created_datetime)
             order by r.compatibility_number desc, r.channel, r.created_datetime)
        from public.app_availability_receipts r), '[]'::jsonb),
    'earliest', coalesce((
      select jsonb_object_agg(n.number::text, public.app_floor_raise_earliest(n.number))
        from (select distinct compatibility_number as number from public.app_availability_receipts) n), '{}'::jsonb));
end;
$function$
