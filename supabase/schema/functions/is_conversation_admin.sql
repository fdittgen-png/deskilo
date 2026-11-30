-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.is_conversation_admin(p_conversation_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
      from public.conversation_participants p
      join public.members m on m.id = p.member_id
     where p.conversation_id = p_conversation_id
       and m.user_id = auth.uid()
       and m.status = 'active'
       and p.left_at is null
       and p.is_admin
  );
$function$
