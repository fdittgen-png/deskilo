-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.leave_conversation(p_conversation_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_was_admin boolean;
  v_remaining int;
begin
  select p.member_id, p.is_admin into v_me, v_was_admin
    from public.conversation_participants p
    join public.members m on m.id = p.member_id
   where p.conversation_id = p_conversation_id
     and m.user_id = auth.uid()
     and p.left_at is null;
  if v_me is null then raise exception 'not in this conversation'; end if;

  update public.conversation_participants
     set left_at = now()
   where conversation_id = p_conversation_id and member_id = v_me;

  -- If the last admin walks out, promote whoever has been there longest
  -- rather than leaving a group nobody can manage. Silent on purpose:
  -- the alternative is refusing to let someone leave, which is worse.
  if v_was_admin and not exists (
    select 1 from public.conversation_participants
     where conversation_id = p_conversation_id
       and left_at is null and is_admin
  ) then
    select count(*) into v_remaining
      from public.conversation_participants
     where conversation_id = p_conversation_id and left_at is null;
    if v_remaining > 0 then
      update public.conversation_participants
         set is_admin = true
       where conversation_id = p_conversation_id
         and member_id = (
           select member_id from public.conversation_participants
            where conversation_id = p_conversation_id and left_at is null
            order by joined_at limit 1
         );
    end if;
  end if;
end;
$function$
