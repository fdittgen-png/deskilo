-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_erasable_member(p_workspace_id uuid)
 RETURNS members
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
begin
  select * into v_member from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
     and (m.status in ('active', 'paused') or m.status = 'exited' and not public.member_erased(m.id));
  if v_member.id is null then
    raise exception 'not a member of this workspace' using errcode = 'DKK28';
  end if;
  return v_member;
end;
$function$
