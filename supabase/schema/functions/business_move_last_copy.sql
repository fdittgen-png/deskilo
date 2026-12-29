-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_last_copy(p_pass text, p_business uuid, p_place uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rooms uuid[];
  v public.business_departures;
  v_since timestamptz;
  v_minutes integer := (public.setting_value(null, 'instance.move_rest_minutes') #>> '{}')::integer;
  v_left text;
  v_release text := public.business_move_secret();
begin
  if not public.business_move_pass_good(p_pass) then return public.business_move_no_pass(); end if;
  -- held until the end: nobody wakes it meanwhile. Before the row of the departure, as every step takes them
  lock table public.businesses_at_rest in access share mode;
  v_rooms := array(select w.id from public.workspaces w where w.id = p_business or w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_business));
  select * into v from public.business_departures d where d.business_id = any (v_rooms) and d.ended_at is null for update;
  if v.id is null or v.place_id is distinct from p_place then
    return public.business_move_no('not_agreed', 'the owner of the business has not agreed to this place');
  end if;
  if v.released_at is not null then return public.business_move_no('released', 'this server has let the business go already: there is no newer copy'); end if;
  select max(r.rested_at) into v_since from public.businesses_at_rest r where r.workspace_id = any (v_rooms) and r.reason = 'moving_away';
  if (select count(*) from public.businesses_at_rest r where r.workspace_id = any (v_rooms) and r.reason = 'moving_away') <> cardinality(v_rooms) then
    return public.business_move_no('not_at_rest', 'the business does not rest because it moves: put it to rest first, with that reason');
  end if;
  if v_since > now() - make_interval(mins => v_minutes) then
    return public.business_move_no('too_early', format('it rests since %s and has to rest for %s minutes before its last copy',
                                                       to_char(v_since at time zone 'UTC', 'YYYY-MM-DD HH24:MI "UTC"'), v_minutes));
  end if;
  select string_agg(distinct coalesce(l.peer_name, o.link_id::text), ', ') into v_left
    from public.business_outbox o left join public.remote_business_links l on l.link_id = o.link_id and l.workspace_id = o.workspace_id
   where o.workspace_id = any (v_rooms) and o.state in ('pending', 'sending');
  if v_left is not null then
    return public.business_move_no('message_waits', 'a message still waits for ' || v_left || ': wake the business until it was sent, then begin the rest again');
  end if;
  select string_agg((e ->> 'kind') || ' (' || (e ->> 'count') || ')', ', ') into v_left
    from jsonb_array_elements(public.business_rest_obstacles(v_rooms)) e;
  if v_left is not null then return public.business_move_no('half_done', 'something is half done and has to end first: ' || v_left); end if;
  update public.business_departures
     set release = v_release, rest_state = public.business_move_rest_state(v_rooms), copy_print = null, copy_rows = null, copy_files = null, copied_at = null
   where id = v.id;
  perform public.business_move_note('last_copy', jsonb_build_object('business', v.business_id, 'place', p_place));
  return jsonb_build_object('business', v.business_id, 'place', p_place, 'server', v.to_server, 'release', public.business_move_print(v_release),
                            'people', public.business_move_codes_make(v.id, v_rooms));
end
$function$
