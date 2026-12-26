-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_member_home_site(p_member_id uuid, p_site_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_ws uuid; v_user uuid;
begin
  select workspace_id, user_id into v_ws, v_user from public.members where id = p_member_id;
  if v_ws is null then raise exception 'unknown member'; end if;
  -- #974 — a member picks their OWN home site; an admin picks anyone's.
  if not (public.has_permission(v_ws, 'manageSites') or (v_user is not null and v_user = auth.uid())) then
    raise exception 'admins only' using errcode = 'DKN01';
  end if;
  if p_site_id is not null then
    perform public.require_feature(v_ws, 'multiSite');
  end if;
  if p_site_id is not null and not exists (select 1 from public.sites where id = p_site_id and workspace_id = v_ws) then
    raise exception 'site is not in this workspace';
  end if;
  update public.members set home_site_id = p_site_id where id = p_member_id;
end;
$function$
