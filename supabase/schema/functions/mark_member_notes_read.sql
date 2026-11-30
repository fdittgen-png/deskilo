-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mark_member_notes_read(p_workspace_id uuid, p_from_member_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
begin
  select * into v_me from public.members
    where workspace_id = p_workspace_id
      and user_id = auth.uid() and status = 'active';
  if v_me.id is null then
    raise exception 'not an active member of this workspace';
  end if;
  update public.member_notes
    set read_at = now()
    where workspace_id = p_workspace_id
      and to_member_id = v_me.id
      and read_at is null
      and (p_from_member_id is null
           or from_member_id = p_from_member_id);
end;
$function$
