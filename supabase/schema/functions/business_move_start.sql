-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_start(p_pass text, p_place uuid, p_release text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.business_places;
  v_rooms uuid[];
begin
  if not public.business_move_pass_good(p_pass) then return public.business_move_no_pass(); end if;
  select * into v from public.business_places p where p.id = p_place for update;
  if v.id is null then return public.business_move_no('no_place', 'there is no such place on this server'); end if;
  if v.server <> public.installation_id() or v.address is distinct from public.instance_own_origin() then
    return public.business_move_no('other_server', 'the place was made under another address: this is not the server it belongs to');
  end if;
  if v.handed_back_at is not null then return public.business_move_no('handed_back', 'the copy was handed back: the place is closed'); end if;
  if v.arrived_at is null then return public.business_move_no('not_arrived', 'no copy has arrived at this place'); end if;
  if v.tries >= 10 and v.last_try_at > now() - make_interval(hours => 1) then return public.business_move_no('tries', 'too many wrong codes: wait an hour'); end if;
  if public.business_move_print(p_release) <> v.release_print then
    update public.business_places set tries = case when last_try_at > now() - make_interval(hours => 1) then tries + 1 else 1 end, last_try_at = now() where id = v.id;
    return public.business_move_no('release', 'this release does not fit the copy that lies here');
  end if;
  if v.started_at is not null then return jsonb_build_object('started_at', v.started_at, 'again', true); end if;
  v_rooms := array(select m.workspace_id from public.business_moves m where m.id = v.move_id and m.copy_fingerprint = v.copy_print order by m.workspace_id);
  begin
    perform public.business_rest_lock(v_rooms);
  exception when sqlstate 'DKR25' then
    return public.business_move_no('busy', 'the server is busy just now: nothing was changed, try again in a moment');
  end;
  if cardinality(v_rooms) = 0
     or (select count(*) from public.businesses_at_rest r where r.workspace_id = any (v_rooms) and r.reason = 'arrived') <> cardinality(v_rooms) then
    return public.business_move_no('not_arrived', 'the business of this place does not lie here as it arrived');
  end if;
  delete from public.businesses_at_rest where workspace_id = any (v_rooms);
  perform set_config('deskilo.at_rest', '', true);
  update public.workspaces set name = name where id = any (v_rooms);
  update public.business_places set started_at = now() where id = v.id returning * into v;
  perform public.business_rest_note(v_rooms, 'woken', jsonb_build_object('reason', 'arrived', 'place', v.id));
  return jsonb_build_object('started_at', v.started_at, 'again', false);
end
$function$
