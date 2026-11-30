-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.leave_account_group(p_group uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_was_admin boolean;
begin
  perform public.mcp_require_native();
  select is_admin into v_was_admin from public.account_group_members
   where group_id = p_group and user_id = auth.uid() and left_at is null;
  if v_was_admin is null then raise exception 'not in this group'; end if;
  update public.account_group_members set left_at = now()
   where group_id = p_group and user_id = auth.uid();
  if v_was_admin and not exists (select 1 from public.account_group_members
                                  where group_id = p_group and left_at is null and is_admin) then
    update public.account_group_members set is_admin = true
     where group_id = p_group and user_id = (
       select user_id from public.account_group_members
        where group_id = p_group and left_at is null order by joined_at limit 1);
  end if;
end;
$function$
