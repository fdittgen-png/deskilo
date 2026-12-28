-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_marks_leave()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.status = 'exited' then
    -- what they said of a link is of no use any more
    delete from public.workspace_whatsapp_group_marks k where k.member_id = new.id and k.joined_at is null;
    update public.workspace_whatsapp_group_marks k set left_at = now(), broken_version = null where k.member_id = new.id;
  else
    update public.workspace_whatsapp_group_marks k set left_at = null where k.member_id = new.id and k.left_at is not null;
  end if;
  return null;
end;
$function$
