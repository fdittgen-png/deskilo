-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_conversation_meta(p_conversation_id uuid, p_title text, p_avatar_path text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_conversation_admin(p_conversation_id) then
    raise exception 'only a group admin can change the group';
  end if;
  begin
    update public.conversations
       set title = coalesce(nullif(btrim(coalesce(p_title, '')), ''), title),
           avatar_path = case
             when p_avatar_path is null then avatar_path
             when p_avatar_path = '' then null
             else p_avatar_path
           end
     where id = p_conversation_id and kind = 'group';
  exception when unique_violation then
    raise exception 'a group with that name already exists';
  end;
end;
$function$
