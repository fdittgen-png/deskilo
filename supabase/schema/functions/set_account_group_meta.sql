-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_account_group_meta(p_group uuid, p_title text, p_description text, p_announce_only boolean)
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
  update public.account_groups
     set title = coalesce(nullif(btrim(coalesce(p_title, '')), ''), title),
         description = left(btrim(coalesce(p_description, description)), 500),
         announce_only = coalesce(p_announce_only, announce_only)
   where id = p_group;
end;
$function$
