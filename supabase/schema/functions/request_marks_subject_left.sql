-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_marks_subject_left()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if exists (select 1 from public.members m
              where m.id = new.subject_member_id and m.user_id is not null and m.status = 'exited')
     and not exists (select 1 from public.event_decisions d
                      where d.event_id = new.id and d.member_id = new.subject_member_id) then
    new.payload := coalesce(new.payload, '{}'::jsonb) || '{"subject_left": true}'::jsonb;
  end if;
  return new;
end;
$function$
