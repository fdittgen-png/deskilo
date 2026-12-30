-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_old_records_begin(p_departure uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  d public.business_departures;
  r public.business_old_records;
  v_rooms uuid[];
  v_keys text[];
  v_on text[];
  v_do text;
begin
  select * into d from public.business_departures x where x.id = p_departure;
  v_rooms := public.business_rest_rooms(d.business_id);
  -- the lock of the rest before the row of the departure, as waking takes them
  perform public.business_rest_lock(v_rooms);
  select * into d from public.business_departures x where x.id = p_departure for update;
  select * into r from public.business_old_records x where x.departure_id = p_departure for update;
  if r.agreed_at is null or r.goes_at > now() or r.began_at is not null or (public.business_old_records_departure(d.business_id)).id is distinct from d.id
     or exists (select 1 from unnest(v_rooms) x where not public.business_moved_away(x)) then return false; end if;
  if public.business_records_unjudged() <> '{}' then
    update public.business_old_records set trouble = 'tables: ' || array_to_string(public.business_records_unjudged(), ', ') where departure_id = p_departure;
    return false;
  end if;
  if public.business_secrets_unjudged() <> '{}' then
    update public.business_old_records set trouble = 'secrets: ' || array_to_string(public.business_secrets_unjudged(), ', ') where departure_id = p_departure;
    return false;
  end if;
  if public.business_buckets_unjudged() <> '{}' then
    update public.business_old_records set trouble = 'buckets: ' || array_to_string(public.business_buckets_unjudged(), ', ') where departure_id = p_departure;
    return false;
  end if;
  v_keys := public.business_keys_unjudged() || public.business_keys_reached(v_rooms);
  if v_keys <> '{}' then
    update public.business_old_records set trouble = 'keys: ' || array_to_string(v_keys, ', ') where departure_id = p_departure;
    return false;
  end if;
  -- what came after the file was saved: the owner reads it first
  if r.file_waived_at is null and public.business_old_records_count(v_rooms) > coalesce(r.file_lines, 0) then
    update public.business_old_records set trouble = 'file' where departure_id = p_departure;
    return false;
  end if;
  insert into public.business_names_kept (business_id, name) select w.id, w.name from public.workspaces w where w.id = any (v_rooms)
  on conflict (business_id) do update set name = excluded.name;
  update public.business_old_records set began_at = now(), rooms = v_rooms, trouble = null, people = public.business_people_of(v_rooms) where departure_id = p_departure;
  perform set_config('deskilo.rest_lets', array_to_string(v_rooms, ','), true);
  v_on := public.business_records_triggers_off('members', '{}');
  update public.members set user_id = null where workspace_id = any (v_rooms) and user_id is not null;
  set constraints all immediate;
  foreach v_do in array v_on loop execute v_do; end loop;
  delete from public.business_move_codes where departure_id = p_departure;
  -- before the rows: afterwards nobody knows after which connections they were named
  perform public.business_secrets_go(v_rooms);
  perform public.business_move_note('old_records_begin', jsonb_build_object('business', d.business_id, 'address', d.to_address));
  return true;
end
$function$
