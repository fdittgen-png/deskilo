-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entry_lead_kept()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_from int;
begin
  if tg_op = 'INSERT' then
    insert into public.session_entry_leaders (workspace_id, entry_id, practitioner_id, role, position)
    values (new.workspace_id, new.id, new.practitioner_id, 'teacher', 0);
    return null;
  end if;
  select l.position into v_from from public.session_entry_leaders l
   where l.entry_id = new.id and l.practitioner_id = new.practitioner_id and l.position > 0;
  if v_from is null then
    update public.session_entry_leaders l set practitioner_id = new.practitioner_id where l.entry_id = new.id and l.position = 0;
  else
    with gone as (delete from public.session_entry_leaders l where l.entry_id = new.id and l.position = 0)
    update public.session_entry_leaders l
       set position = case when l.position = v_from then 0 else l.position - 1 end,
           role = case when l.position = v_from then 'teacher' else l.role end
     where l.entry_id = new.id and l.position >= v_from;
  end if;
  return null;
end;
$function$
