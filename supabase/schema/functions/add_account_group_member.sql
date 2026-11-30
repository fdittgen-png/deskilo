-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.add_account_group_member(p_group uuid, p_user uuid)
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
  if (select count(*) from public.account_group_members
       where group_id = p_group and left_at is null) >= 50 then
    raise exception 'a group holds at most 50 people';
  end if;
  if not public.account_field_visible_to(p_user, 'reachability', auth.uid()) then
    raise exception 'recipient unavailable';
  end if;
  insert into public.account_group_members (group_id, user_id, added_by)
  values (p_group, p_user, auth.uid())
  on conflict (group_id, user_id) do update
    set left_at = null, joined_at = now(), is_admin = false, added_by = auth.uid(), last_read_at = null;
end;
$function$
