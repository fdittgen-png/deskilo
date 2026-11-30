-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.note_push_mentions(p_note uuid)
 RETURNS uuid[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(p.member_id), '{}'::uuid[])
    from public.member_notes n
    join public.conversation_participants p
      on p.conversation_id = n.conversation_id and p.left_at is null
   where n.id = p_note
     and n.conversation_id is not null
     and p.member_id <> n.from_member_id
     and p.member_id = any(public.message_mention_ids(n.body))
     and public.feature_effective(n.workspace_id, 'messageMentions')
$function$
