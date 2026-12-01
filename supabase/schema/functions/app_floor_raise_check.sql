-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.app_floor_raise_check(p_number integer)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_earliest date := public.app_floor_raise_earliest(p_number);
begin
  if v_earliest is null or public.platform_today() < v_earliest then
    perform public.refuse('DKY01',
      jsonb_build_object('number', p_number, 'earliest', v_earliest, 'promised', public.app_promised_channels()),
      'the app floor may not be raised yet');
  end if;
end;
$function$
