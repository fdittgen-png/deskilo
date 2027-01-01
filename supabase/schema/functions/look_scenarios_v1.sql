-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.look_scenarios_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null and not public.look_call() then
    perform public.refuse('DKN01', null, 'the examples are read through the door for visitors');
  end if;
  return jsonb_build_object(
    'in_search_engines', public.setting_value(null, 'instance.look_in_search_engines'),
    'visit_minutes', public.setting_value(null, 'instance.look_visit_minutes'),
    'scenarios', coalesce((
      select jsonb_agg((s.file - 'businesses' - 'format' - 'version') || jsonb_build_object('businesses', b.list) order by s.file ->> 'first_day' desc, s.key)
        from public.look_scenarios s
       cross join lateral (
         select jsonb_agg(jsonb_build_object('id', w.id, 'name', w.name, 'about', e.entry -> 'about',
                                             'sights', case when x.member_user is null then '["owner"]'::jsonb else '["owner", "member"]'::jsonb end,
                                             'today', public.workspace_today(w.id)) order by e.place) as list
           from public.shown_businesses x join public.workspaces w on w.id = x.workspace_id
           join lateral jsonb_array_elements(s.file -> 'businesses') with ordinality e(entry, place) on e.entry ->> 'name' = w.name
          where x.scenario_key = s.key and public.look_open(x.workspace_id)) b
       where b.list is not null), '[]'::jsonb));
end
$function$
