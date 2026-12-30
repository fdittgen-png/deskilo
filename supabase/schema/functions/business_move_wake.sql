-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_wake(p_pass text, p_business uuid, p_place uuid, p_code text)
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
  v_rooms := array(select w.id from public.workspaces w
                    where w.id = p_business or w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_business));
  if cardinality(v_rooms) > 0 then
    begin
      perform public.business_rest_lock(v_rooms);
    exception when sqlstate 'DKR25' then
      return public.business_move_no('busy', 'the server is busy just now: nothing was changed, try again in a moment');
    end;
  end if;
  -- the index on the place lets at most one departure be let go to it
  select * into v from public.business_departures d
   where d.business_id = any (v_rooms) and d.place_id = p_place and d.released_at is not null for update;
  if exists (select 1 from public.business_old_records r join public.business_departures d on d.id = r.departure_id
              where d.place_id = p_place and r.began_at is not null) then
    return public.business_move_no('records_go', 'its owner agreed that the old records are deleted, and that has begun: it cannot go on here');
  end if;
  if v.id is null then
    return public.business_move_no('not_released', 'this server has not let go of a business to that place: wake it in the app');
  end if;
  if v.tries >= 10 and v.last_try_at > now() - make_interval(hours => 1) then
    return public.business_move_no('tries', 'too many wrong codes: wait an hour');
  end if;
  if public.business_move_print(p_code) <> v.hand_back_print then
    update public.business_departures set tries = case when last_try_at > now() - make_interval(hours => 1) then tries + 1 else 1 end, last_try_at = now() where id = v.id;
    return public.business_move_no('code', 'this is not the code of the hand-back');
  end if;
  if v.ended_at is not null then return jsonb_build_object('ended_at', v.ended_at, 'again', true); end if;
  delete from public.businesses_at_rest where workspace_id = any (v_rooms) and reason = 'moved_away';
  perform set_config('deskilo.at_rest', '', true);
  update public.workspaces set name = name where id = any (v_rooms);
  perform public.business_moved_is_back(v_rooms);
  delete from public.business_old_records where departure_id = v.id;
  delete from public.business_move_codes where departure_id = v.id;
  update public.business_departures set ended_at = now(), ended_how = 'handed_back', release = null where id = v.id returning * into v;
  perform public.business_rest_note(v_rooms, 'woken', jsonb_build_object('reason', 'moved_away', 'place', p_place));
  return jsonb_build_object('ended_at', v.ended_at, 'again', false);
end
$function$
