-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_conversation_prefs(p_conversation_id uuid, p_pinned boolean DEFAULT NULL::boolean, p_muted boolean DEFAULT NULL::boolean, p_archived boolean DEFAULT NULL::boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_me uuid;
begin
  select p.member_id into v_me
    from public.conversation_participants p
    join public.members m on m.id = p.member_id
   where p.conversation_id = p_conversation_id
     and m.user_id = auth.uid() and m.status = 'active'
     and p.left_at is null;
  if v_me is null then raise exception 'not a participant'; end if;
  update public.conversation_participants
     set pinned_at = case when p_pinned is null then pinned_at
                          when p_pinned then coalesce(pinned_at, now())
                          else null end,
         muted = coalesce(p_muted, muted),
         archived_at = case when p_archived is null then archived_at
                            when p_archived then coalesce(archived_at, now())
                            else null end
   where conversation_id = p_conversation_id and member_id = v_me;
end;
$function$
