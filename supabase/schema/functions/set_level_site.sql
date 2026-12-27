-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_level_site(p_level_id uuid, p_site_id uuid, p_day date DEFAULT NULL::date)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_today date;
  v_day date;
  v_open date;
begin
  select workspace_id into v_ws from public.levels where id = p_level_id;
  if v_ws is null then perform public.refuse('DKN04', '{"reason": "level_unknown"}'::jsonb, 'unknown level'); end if;
  if not public.has_permission(v_ws, 'manageSites') then raise exception 'admins only' using errcode = 'DKN01'; end if;
  if p_site_id is not null then perform public.require_feature(v_ws, 'multiSite'); end if;
  -- two people who move one floor at once: the second waits here and finds what the first recorded
  perform pg_advisory_xact_lock(hashtext(v_ws::text));
  if p_site_id is not null and not exists (select 1 from public.sites where id = p_site_id and workspace_id = v_ws) then
    perform public.refuse('DKN04', '{"reason": "site_unknown"}'::jsonb, 'site is not in this workspace');
  end if;
  v_today := public.workspace_today(v_ws);
  v_day := coalesce(p_day, v_today);
  if v_day > v_today then
    perform public.refuse('DKG11', '{"field": "day", "reason": "ahead"}'::jsonb, 'a floor moves today or on a day that is over');
  end if;
  v_open := public.site_day_open_from(v_ws, v_day);
  if v_day < v_open then
    perform public.refuse('DKG11', jsonb_build_object('field', 'day', 'reason', 'closed', 'open_from', v_open),
      format('the books are closed; the first open day is %s', v_open));
  end if;
  if public.level_site_record(v_ws, p_level_id, coalesce(p_site_id, (public.default_site(v_ws)).id), p_site_id is not null, v_day) then
    update public.levels set site_id = p_site_id where id = p_level_id and site_id is distinct from p_site_id;
    perform public.lease_floors_check(v_ws, array[p_level_id], v_day);
  end if;
end;
$function$
