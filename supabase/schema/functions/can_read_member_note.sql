-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.can_read_member_note(p_workspace uuid, p_from uuid, p_to uuid, p_conversation uuid, p_created_at timestamp with time zone)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
      from public.members m
     where m.user_id = auth.uid()
       and m.workspace_id = p_workspace
       and m.status = 'active'
       and (
         m.id = p_from
         or (p_conversation is null and m.id = p_to)
         or (p_conversation is null and p_to is null
             and (m.is_admin or m.is_owner))
         or (p_conversation is not null and exists (
               select 1
                 from public.conversation_participants p
                where p.conversation_id = p_conversation
                  and p.member_id = m.id
                  and (p.left_at is null or p.left_at > p_created_at)))
       )
  );
$function$
