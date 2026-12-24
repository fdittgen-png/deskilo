-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_employment_status(p_member uuid, p_employed boolean DEFAULT NULL::boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_member public.members;
begin
 perform public.mcp_require_native(); if auth.uid() is null then raise exception 'not authenticated'; end if;
 select * into v_member from public.members where id=p_member;
 if v_member.id is null or not (coalesce(v_member.user_id=auth.uid(),false) or public.is_owner_of(v_member.workspace_id)) then raise exception 'employment unavailable'; end if;
 if p_employed is not null then
  if not public.is_owner_of(v_member.workspace_id) then raise exception 'owner required'; end if;
  perform public.employment_switch(v_member.workspace_id, p_member, p_employed);
  insert into public.member_employment(member_id,employed) values(p_member,p_employed)
  on conflict(member_id) do update set employed=excluded.employed;
 end if;
 return public.employment_on(p_member, public.workspace_today(v_member.workspace_id));
end;
$function$
