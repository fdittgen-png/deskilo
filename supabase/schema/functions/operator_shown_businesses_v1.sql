-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_shown_businesses_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(true);
  return jsonb_build_object(
    'scenarios', coalesce((select jsonb_agg(s.file order by s.file ->> 'first_day' desc, s.key) from public.look_scenarios s), '[]'::jsonb),
    'shown', coalesce((
      select jsonb_agg(jsonb_build_object(
               'business_id', w.id, 'name', w.name, 'scenario', s.scenario_key, 'since', s.shown_at, 'open', public.look_open(w.id),
               'owner', coalesce(nullif(public.profile_full_name(po), ''), po.display_name),
               'member', coalesce(nullif(public.profile_full_name(pm), ''), pm.display_name),
               'waits_for', coalesce((select jsonb_agg(distinct o.name) from public.workspaces o
                                       where o.id in (select unnest(s.related) union select m.workspace_id from public.members m where m.user_id in (s.owner_user, s.member_user))
                                         and not exists (select 1 from public.shown_businesses y where y.workspace_id = o.id)), '[]'::jsonb)) order by s.scenario_key, w.name, w.id)
        from public.shown_businesses s join public.workspaces w on w.id = s.workspace_id
        left join public.profiles po on po.id = s.owner_user left join public.profiles pm on pm.id = s.member_user), '[]'::jsonb),
    'could_be', coalesce((
      select jsonb_agg(jsonb_build_object('business_id', w.id, 'name', w.name) order by w.name, w.id)
        from public.businesses_at_rest r join public.workspaces w on w.id = r.workspace_id
       where w.environment = 'dev' and r.reason in ('other', 'moving_away', 'arrived')
         and not exists (select 1 from public.shown_businesses y where y.workspace_id = w.id)), '[]'::jsonb),
    'days', coalesce((select jsonb_agg(jsonb_build_object('day', d.day, 'visitors', d.visitors, 'visits', d.visits) order by d.day desc)
                        from (select * from public.look_days order by day desc limit 31) d), '[]'::jsonb));
end
$function$
