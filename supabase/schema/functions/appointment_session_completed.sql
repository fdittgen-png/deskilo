-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.appointment_session_completed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_b public.session_bookings;
  v_d uuid;
  v_cost text;
begin
  for v_b in select * from public.session_bookings b where b.session_id = new.id and b.state in ('attended', 'no_show')
              order by b.id
  loop
    select d.id into v_d from public.session_deposits d where d.booking_id = v_b.id and d.state = 'paid' and d.outcome is null;
    continue when v_d is null;
    if v_b.state = 'attended' then
      perform public.session_deposit_remainder(v_d);
    else
      select r.rules ->> 'no_show_cost' into v_cost from public.session_rule_versions r
       where r.workspace_id = new.workspace_id and r.service_id = new.service_id and r.version = v_b.rule_version;
      perform public.session_deposit_conclude(v_d, coalesce(v_cost, 'credit') <> 'nothing');
    end if;
  end loop;
  return null;
end;
$function$
