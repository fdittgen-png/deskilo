-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.direct_conversation(p_workspace_id uuid, p_other_member_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
  v_other public.members;
  v_id uuid;
begin
  v_me := public.my_active_member(p_workspace_id);
  if p_other_member_id = v_me.id then
    raise exception 'cannot open a thread with yourself';
  end if;
  select * into v_other from public.members
   where id = p_other_member_id
     and workspace_id = p_workspace_id
     and status = 'active';
  if v_other.id is null then raise exception 'no such member'; end if;

  -- Exactly two participants, both of them these two.
  select c.id into v_id
    from public.conversations c
   where c.workspace_id = p_workspace_id
     and c.kind = 'direct'
     and (select count(*) from public.conversation_participants p
           where p.conversation_id = c.id) = 2
     and exists (select 1 from public.conversation_participants p
                  where p.conversation_id = c.id and p.member_id = v_me.id)
     and exists (select 1 from public.conversation_participants p
                  where p.conversation_id = c.id
                    and p.member_id = p_other_member_id)
   limit 1;
  if v_id is not null then return v_id; end if;

  perform public.require_feature(p_workspace_id, 'memberNotifications');
  insert into public.conversations (workspace_id, kind, created_by)
    values (p_workspace_id, 'direct', v_me.id)
    returning id into v_id;
  insert into public.conversation_participants (conversation_id, member_id)
    values (v_id, v_me.id), (v_id, p_other_member_id);
  return v_id;
end;
$function$
