-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_group_members_of(p_group uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if not public.account_group_member(p_group) then raise exception 'group unavailable'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object(
            'user_id', m.user_id, 'name', public.account_display_name(m.user_id),
            'is_admin', m.is_admin, 'joined_at', m.joined_at)
          order by m.is_admin desc, m.joined_at)
          from public.account_group_members m
         where m.group_id = p_group and m.left_at is null), '[]'::jsonb);
end;
$function$
