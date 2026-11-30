-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unarchive_conversation_on_message()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.conversation_id is not null then
    update public.conversation_participants
       set archived_at = null
     where conversation_id = new.conversation_id
       and archived_at is not null;
  end if;
  return new;
end;
$function$
