-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.level_sites_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated() or public.has_permission(p_workspace_id, 'manageSites') is not true then
    perform public.refuse('DKN01', null, 'the sites of the floors are shown to whoever sets them');
  end if;
  perform public.require_feature(p_workspace_id, 'multiSite');
  return (
    with marked as (
      select s.*, s.site_id is distinct from lag(s.site_id) over (partition by s.floor_id order by s.from_day) as first
        from public.floor_site_spans(p_workspace_id) s
    ), numbered as (
      select m.*, count(*) filter (where m.first) over (partition by m.floor_id order by m.from_day) as n from marked m
    ), spans as (
      select x.floor_id, x.n, x.site_id, max(x.name) as name, min(x.from_day) as from_day, max(x.until_day) as until_day,
             max(x.taken_over_on) as taken_over_on
        from numbered x group by x.floor_id, x.n, x.site_id
    )
    select jsonb_build_object('today', public.workspace_today(p_workspace_id),
             'open_from', public.site_day_open_from(p_workspace_id, '-infinity'),
             'floors', coalesce(jsonb_agg(f.floor order by f.floor_id), '[]'))
      from (select s.floor_id, jsonb_build_object('level_id', s.floor_id, 'spans', jsonb_agg(jsonb_build_object(
                     'site_id', s.site_id, 'name', coalesce(s.name, ''), 'from', nullif(s.from_day, '-infinity'),
                     'to', nullif(s.until_day, 'infinity') - 1, 'taken_over_on', s.taken_over_on) order by s.n)) as floor
              from spans s group by s.floor_id) f);
end;
$function$
