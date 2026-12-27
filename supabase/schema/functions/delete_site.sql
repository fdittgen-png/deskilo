-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.delete_site(p_site_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_site public.sites;
begin
  select * into v_site from public.sites where id = p_site_id;
  if v_site.id is null then perform public.refuse('DKN04', '{"reason": "site_unknown"}'::jsonb, 'unknown site'); end if;
  if not public.has_permission(v_site.workspace_id, 'manageSites') then raise exception 'admins only' using errcode = 'DKN01'; end if;
  perform pg_advisory_xact_lock(hashtext(v_site.workspace_id::text));
  -- read under the lock: another site may have become the default one
  if (select s.is_default from public.sites s where s.id = p_site_id) then perform public.refuse('DKG11', '{"field": "site", "reason": "is_default"}'::jsonb, 'the default site cannot be deleted'); end if;
  update public.levels set site_id = null where site_id = p_site_id;
  update public.members set home_site_id = null where home_site_id = p_site_id;
  delete from public.sites where id = p_site_id;
end;
$function$
