-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_old_records_ask_v1(p_business uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d public.business_departures;
begin
  perform public.instance_operator_require(true);
  d := public.business_old_records_departure(p_business);
  if d.id is null then
    perform public.refuse('DKR27', jsonb_build_object('reason', 'not_moved'), 'this business has not moved, or its records are gone');
  end if;
  insert into public.business_old_records as x (departure_id, asks_at) values (d.id, now())
  on conflict (departure_id) do update set asks_at = now() where x.agreed_at is null;
  return public.operator_old_records_v1();
end
$function$
