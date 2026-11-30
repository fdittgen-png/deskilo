-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remove_account_group_member(p_group uuid, p_user uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if not public.account_group_admin(p_group) then
    raise exception 'only a group admin can change the group';
  end if;
  if p_user = auth.uid() then raise exception 'use leave to leave a group'; end if;
  update public.account_group_members set left_at = now()
   where group_id = p_group and user_id = p_user and left_at is null;
end;
$function$
