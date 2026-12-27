-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_level_site(p_level_id uuid, p_site_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_ws uuid;
begin
  select workspace_id into v_ws from public.levels where id = p_level_id;
  if v_ws is null then perform public.refuse('DKN04', '{"reason": "level_unknown"}'::jsonb, 'unknown level'); end if;
  if not public.has_permission(v_ws, 'manageSites') then raise exception 'admins only' using errcode = 'DKN01'; end if;
  if p_site_id is not null then perform public.require_feature(v_ws, 'multiSite'); end if;
  perform pg_advisory_xact_lock(hashtext(v_ws::text));
  if p_site_id is not null and not exists (select 1 from public.sites where id = p_site_id and workspace_id = v_ws) then
    perform public.refuse('DKN04', '{"reason": "site_unknown"}'::jsonb, 'site is not in this workspace');
  end if;
  update public.levels set site_id = p_site_id where id = p_level_id;
end;
$function$
