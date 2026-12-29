-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_wake_business_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rooms uuid[];
  v public.businesses_at_rest;
begin
  perform public.instance_operator_require(true);
  v_rooms := public.business_rest_rooms(p_workspace_id);
  perform public.business_rest_lock(v_rooms);
  select * into v from public.businesses_at_rest r where r.workspace_id = p_workspace_id;
  if v.workspace_id is null then
    perform public.refuse('DKR26', jsonb_build_object('reason', 'not_at_rest'), 'this business is not at rest');
  end if;
  if v.reason = 'moved_away' then
    perform public.refuse('DKR26', jsonb_build_object('reason', 'moved_away'),
                          'this server has let the business go: it goes on here only with the code of the hand-back from the new server');
  end if;
  if v.reason = 'arrived' then
    perform public.refuse('DKR26', jsonb_build_object('reason', 'arrived'),
                          'this copy came from another server and has not started: it starts with the switch of its move, never by waking it');
  end if;
  delete from public.business_move_codes c using public.business_departures d
   where d.id = c.departure_id and d.business_id = any (v_rooms) and d.ended_at is null and d.released_at is null;
  update public.business_departures set release = null, rest_state = null, copy_print = null, copy_rows = null, copy_files = null, copied_at = null
   where business_id = any (v_rooms) and ended_at is null and released_at is null;
  delete from public.businesses_at_rest where workspace_id = any (v_rooms);
  perform set_config('deskilo.at_rest', '', true);
  update public.workspaces set name = name where id = any (v_rooms);
  perform public.business_rest_note(v_rooms, 'woken', jsonb_build_object('reason', v.reason, 'since', v.rested_at, 'rights_used', v.rights_used));
  return jsonb_build_object('at_rest', false, 'since', null, 'reason', null, 'businesses', to_jsonb(v_rooms));
end
$function$
