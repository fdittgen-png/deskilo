-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_absence_decided()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ends timestamptz := (new.payload ->> 'ends_at')::timestamptz;
  v_known uuid[];
  v_new record;
  a public.member_absences;
begin
  if new.type <> 'member_absence' or old.status <> 'pending' or new.status = 'pending' then
    return new;
  end if;
  select * into a from public.member_absences x
   where x.workspace_id = new.workspace_id and x.id = (new.payload ->> 'absence_id')::uuid;
  if new.status = 'confirmed' then
    v_known := array(select l.session_id from public.absence_leads(a.workspace_id, a.member_id, tstzrange(a.starts_at, v_ends, '[)')) l);
    perform public.session_timetable_lock(new.workspace_id);
    perform public.session_leaders_lock(array(select p.id from public.session_practitioners p
                                               where p.workspace_id = a.workspace_id and p.member_id = a.member_id));
    -- a statement of its own after the locks: it sees what the one waited for left
    select s.id, s.starts_at into v_new
      from public.absence_leads(a.workspace_id, a.member_id, tstzrange(a.starts_at, v_ends, '[)')) l
      join public.sessions s on s.id = l.session_id
     where l.session_id <> all (v_known) order by s.starts_at limit 1;
    if v_new.id is not null then
      perform public.refuse('DKO02', jsonb_build_object('reason', 'class_assigned', 'session_id', v_new.id, 'starts_at', v_new.starts_at),
        'a class was given to this person meanwhile');
    end if;
  end if;
  select * into a from public.member_absences x where x.id = a.id for update;
  if new.status = 'confirmed' and a.state in ('requested', 'approved') then
    update public.member_absences
       set state = 'approved', ends_at = v_ends, last_day = (new.payload ->> 'last_day')::date
     where id = a.id;
  elsif a.state = 'requested' then
    update public.member_absences set state = case new.status when 'withdrawn' then 'withdrawn' else 'declined' end
     where id = a.id;
  end if;
  return new;
end;
$function$
