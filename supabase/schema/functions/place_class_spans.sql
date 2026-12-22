-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.place_class_spans(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS TABLE(place_kind text, place_id uuid, starts_at timestamp with time zone, ends_at timestamp with time zone, title text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.is_member_of(p_workspace_id) then
    raise exception 'the classes of a business are read by its members' using errcode = 'DKN01', detail = 'not_allowed';
  end if;
  if p_to <= p_from or p_to - p_from > make_interval(days => 62) then
    raise exception 'a window of at most 62 days' using errcode = 'DKN01', detail = 'window';
  end if;
  return query
    select rm.place_kind, rm.place_id, lower(s.occupied), upper(s.occupied), coalesce(sv.name, '')
      from public.sessions s
      join public.session_rooms rm on rm.id = s.room_id
      left join public.services sv on sv.id = s.service_id
     where s.workspace_id = p_workspace_id and rm.place_id is not null
       and public.session_state_occupies(s.state)
       and s.occupied && tstzrange(p_from, p_to)
    union all
    -- a reserved room is taken like a class's, without saying whose it is
    select rm.place_kind, rm.place_id, x.starts_at, x.ends_at, ''::text
      from public.session_room_reservations x
      join public.session_rooms rm on rm.workspace_id = x.workspace_id and rm.id = x.room_id
     where x.workspace_id = p_workspace_id and rm.place_id is not null and x.state in ('requested', 'reserved')
       and tstzrange(x.starts_at, x.ends_at, '[)') && tstzrange(p_from, p_to)
     order by 3;
end;
$function$
