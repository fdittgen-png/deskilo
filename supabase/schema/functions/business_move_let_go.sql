-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_let_go(p_pass text, p_receipt jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.business_departures;
  v_rooms uuid[];
begin
  if not public.business_move_pass_good(p_pass) then return public.business_move_no_pass(); end if;
  if jsonb_typeof(p_receipt) is distinct from 'object' or octet_length(p_receipt::text) > 4000 or p_receipt -> 'format' is distinct from '1'::jsonb then
    return public.business_move_no('receipt_text', 'this is not a receipt, or not all of it');
  end if;
  select * into v from public.business_departures d
   where d.place_id::text = p_receipt ->> 'place' and d.business_id::text = p_receipt ->> 'business' and d.ended_at is null;
  if v.id is null then return public.business_move_no('receipt_place', 'no business of this server goes to the place of this receipt'); end if;
  v_rooms := array(select w.id from public.workspaces w
                    where w.id = v.business_id or w.pair_id = (select x.pair_id from public.workspaces x where x.id = v.business_id));
  -- the lock of the rest before the row of the departure, as waking takes them
  begin
    perform public.business_rest_lock(v_rooms);
  exception when sqlstate 'DKR25' then
    return public.business_move_no('busy', 'the server is busy just now: nothing was changed, try again in a moment');
  end;
  select * into v from public.business_departures d where d.id = v.id and d.ended_at is null for update;
  if v.id is null or v.copy_print is null or v.release is null then
    return public.business_move_no('no_copy', 'there is no last copy, or the business was woken after it: make a new last copy');
  end if;
  if (p_receipt ->> 'server', p_receipt ->> 'copy', p_receipt ->> 'release', p_receipt ->> 'rows', p_receipt ->> 'files')
     is distinct from (v.to_server::text, v.copy_print, public.business_move_print(v.release), v.copy_rows::text, v.copy_files::text) then
    return public.business_move_no('receipt', 'this receipt is not the one of the last copy: that copy has to arrive there first');
  end if;
  if v.released_at is not null then return jsonb_build_object('released_at', v.released_at, 'again', true); end if;
  if (select count(*) from public.businesses_at_rest r where r.workspace_id = any (v_rooms) and r.reason = 'moving_away') <> cardinality(v_rooms)
     or public.business_move_rest_state(v_rooms) is distinct from v.rest_state then
    return public.business_move_no('changed', 'something changed after the last copy began (a person left or was erased, a record was read, a file '
                                              || 'changed, or it was woken): make a new last copy');
  end if;
  if public.business_rest_obstacles(v_rooms) <> '[]'::jsonb then
    return public.business_move_no('half_done', 'something of the business is half done: nothing was changed');
  end if;
  update public.businesses_at_rest set reason = 'moved_away' where workspace_id = any (v_rooms);
  update public.business_departures set released_at = now() where id = v.id returning * into v;
  perform public.business_moved_push(v.id);
  perform public.business_moved_tell(v_rooms, v.to_address);
  perform public.business_move_note('let_go', jsonb_build_object('business', v.business_id, 'place', v.place_id, 'address', v.to_address));
  return jsonb_build_object('released_at', v.released_at, 'again', false);
end
$function$
