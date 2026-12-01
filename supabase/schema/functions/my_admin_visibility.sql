-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_admin_visibility(p_workspace uuid, p_visible boolean DEFAULT NULL::boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_member uuid;
begin
 perform public.mcp_require_native(); if auth.uid() is null then raise exception 'not authenticated'; end if;
 select id into v_member from public.members where workspace_id=p_workspace and user_id=auth.uid() and status='active' and (is_admin or is_owner);
 if v_member is null then raise exception 'administrator required'; end if;
 if p_visible is not null then
  insert into public.member_public_contact(member_id,visible) values(v_member,p_visible)
  on conflict(member_id) do update set visible=excluded.visible;
 end if;
 return coalesce((select visible from public.member_public_contact where member_id=v_member),false);
end;
$function$
