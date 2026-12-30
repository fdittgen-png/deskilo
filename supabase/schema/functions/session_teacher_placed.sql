-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_teacher_placed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'UPDATE' and (new.session_id, new.practitioner_id, new.role) is not distinct from (old.session_id, old.practitioner_id, old.role) then
    return null;
  end if;
  if tg_op <> 'INSERT' then
    delete from public.session_teacher_placements t where t.session_id = old.session_id and t.practitioner_id = old.practitioner_id;
  end if;
  if tg_op <> 'DELETE' and new.role = 'teacher'
     and exists (select 1 from public.sessions s where s.id = new.session_id and s.origin = 'appointment') then
    -- public.business_now(new.workspace_id) is the time of the transaction, as in a booking's created_datetime: a booking and the teacher it is made with
    -- have the same one
    insert into public.session_teacher_placements (workspace_id, session_id, practitioner_id, placed_by, placed_at)
    values (new.workspace_id, new.session_id, new.practitioner_id, auth.uid(), public.business_now(new.workspace_id));
  end if;
  return null;
end;
$function$
