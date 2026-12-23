-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_lead_kept()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_from int;
begin
  if tg_op = 'INSERT' then
    insert into public.session_leaders (workspace_id, session_id, practitioner_id, role, position, engagement_id)
    values (new.workspace_id, new.id, new.practitioner_id, 'teacher', 0, new.engagement_id);
    return null;
  end if;
  if (new.practitioner_id, new.engagement_id) is distinct from (old.practitioner_id, old.engagement_id) then
    select l.position into v_from from public.session_leaders l
     where l.session_id = new.id and l.practitioner_id = new.practitioner_id and l.position > 0;
    if v_from is null then
      update public.session_leaders l set practitioner_id = new.practitioner_id, engagement_id = new.engagement_id
       where l.session_id = new.id and l.position = 0;
    else
      with gone as (delete from public.session_leaders l where l.session_id = new.id and l.position = 0)
      update public.session_leaders l
         set position = case when l.position = v_from then 0 else l.position - 1 end,
             role = case when l.position = v_from then 'teacher' else l.role end
       where l.session_id = new.id and l.position >= v_from;
    end if;
  end if;
  -- another day or another service may be another engagement; a session completed takes the one in force where none is stated
  if (new.service_id, new.starts_at) is distinct from (old.service_id, old.starts_at)
     or (new.state = 'completed' and old.state <> 'completed') then
    update public.session_leaders l set engagement_id = l.engagement_id
     where l.session_id = new.id and l.position > 0 and l.role = 'teacher'
       and (l.engagement_id is null or (new.service_id, new.starts_at) is distinct from (old.service_id, old.starts_at));
  end if;
  return null;
end;
$function$
