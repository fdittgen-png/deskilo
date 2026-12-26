-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.send_member_note(p_workspace_id uuid, p_to_member_id uuid, p_body text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sender public.members;
  v_target public.members;
  v_note_id uuid;
begin
  select * into v_sender from public.members
    where workspace_id = p_workspace_id
      and user_id = auth.uid() and status = 'active';
  if v_sender.id is null then
    raise exception 'not an active member of this workspace';
  end if;
  if length(btrim(coalesce(p_body, ''))) not between 1 and 500 then
    raise exception 'the message must be 1-500 characters';
  end if;

  if p_to_member_id is null then
    -- Broadcast to all admins incl. the owner: an admin surface.
    if not (v_sender.is_admin or v_sender.is_owner) then
      raise exception 'only admins may notify all admins' using errcode = 'DKN01';
    end if;
  else
    select * into v_target from public.members
      where id = p_to_member_id and workspace_id = p_workspace_id
        and status = 'active';
    if v_target.id is null then
      raise exception 'unknown recipient';
    end if;
    if v_target.id = v_sender.id then
      raise exception 'you cannot notify yourself';
    end if;
  end if;

  perform public.require_feature(p_workspace_id, 'memberNotifications');
  insert into public.member_notes
      (workspace_id, from_member_id, to_member_id, body)
    values (p_workspace_id, v_sender.id, p_to_member_id, btrim(p_body))
    returning id into v_note_id;
  return v_note_id;
end;
$function$
