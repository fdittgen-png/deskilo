-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_account_group_admin(p_group uuid, p_user uuid, p_admin boolean)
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
  if not exists (select 1 from public.account_group_members
                  where group_id = p_group and user_id = p_user and left_at is null) then
    raise exception 'not in this group';
  end if;
  if not p_admin and not exists (select 1 from public.account_group_members
                                  where group_id = p_group and left_at is null and is_admin
                                    and user_id <> p_user) then
    raise exception 'a group needs at least one admin';
  end if;
  update public.account_group_members set is_admin = p_admin
   where group_id = p_group and user_id = p_user;
end;
$function$
