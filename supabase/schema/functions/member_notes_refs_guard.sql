-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_notes_refs_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_users uuid[];
  v_ws uuid;
begin
  if new.body is null or position('[' in new.body) = 0 then return new; end if;
  if new.conversation_id is not null then
    select coalesce(array_agg(m.user_id), '{}') into v_users
      from public.conversation_participants p
      join public.members m on m.id = p.member_id
     where p.conversation_id = new.conversation_id and p.left_at is null;
  elsif new.to_member_id is not null then
    select coalesce(array_agg(m.user_id), '{}') into v_users
      from public.members m where m.id in (new.from_member_id, new.to_member_id);
  else
    -- a broadcast to the whole workspace: only that workspace's own things
    for v_ws in select unnest(public.message_body_workspaces(new.body)) loop
      if v_ws <> new.workspace_id then
        raise exception 'references are only shared with members of the same workspace';
      end if;
    end loop;
    return new;
  end if;
  if not public.message_refs_allowed(new.body, v_users) then
    raise exception 'references are only shared with members of the same workspace';
  end if;
  return new;
end;
$function$
