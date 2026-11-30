-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_conversation_details(p_conversation_id uuid, p_description text, p_announce_only boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_conversation_admin(p_conversation_id) then
    raise exception 'only a group admin can change the group';
  end if;
  update public.conversations
     set description = left(btrim(coalesce(p_description, '')), 500),
         announce_only = coalesce(p_announce_only, announce_only)
   where id = p_conversation_id and kind = 'group';
end;
$function$
