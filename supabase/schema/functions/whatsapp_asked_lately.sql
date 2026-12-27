-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_asked_lately(p_me uuid, p_other uuid, p_other_member uuid, p_only_other boolean)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.message_events e
     where e.event = 'whatsapp_asked' and (e.actor_user_id = p_other or (not p_only_other and e.actor_user_id = p_me))
       and e.created_at > now() - make_interval(days => 7)
       and case e.detail ->> 'context_kind'
             when 'account_conversation' then exists (
               select 1 from public.account_conversations c
                where c.id = (e.detail ->> 'context_id')::uuid
                  and c.user_a = least(p_me, p_other) and c.user_b = greatest(p_me, p_other))
             else 2 = (
               select count(distinct p.member_id) from public.conversation_participants p
                 join public.members m on m.id = p.member_id
                where p.conversation_id = (e.detail ->> 'context_id')::uuid
                  and (m.user_id in (p_me, p_other) or m.id = p_other_member)) end);
$function$
