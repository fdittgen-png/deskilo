-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_participant_admin(p_conversation_id uuid, p_member_id uuid, p_admin boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.is_conversation_admin(p_conversation_id) then
    raise exception 'only a group admin can change the group';
  end if;
  if not exists (select 1 from public.conversation_participants
                  where conversation_id = p_conversation_id and member_id = p_member_id
                    and left_at is null) then
    raise exception 'not in this group';
  end if;
  if not p_admin and not exists (
    select 1 from public.conversation_participants
     where conversation_id = p_conversation_id and left_at is null and is_admin
       and member_id <> p_member_id) then
    raise exception 'a group needs at least one admin';
  end if;
  update public.conversation_participants set is_admin = p_admin
   where conversation_id = p_conversation_id and member_id = p_member_id;
end;
$function$
