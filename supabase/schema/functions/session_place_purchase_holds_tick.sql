-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_purchase_holds_tick()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_lapsed int := 0;
begin
  for v_id in select d.id from public.session_place_purchases d where d.state = 'held' and d.hold_until <= now()
               order by d.hold_until, d.id
  loop
    if public.session_place_purchase_lapse(v_id, false) then
      v_lapsed := v_lapsed + 1;
    end if;
  end loop;
  return jsonb_build_object('holds_lapsed', v_lapsed);
end;
$function$
