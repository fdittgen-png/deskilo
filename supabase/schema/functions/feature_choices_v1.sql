-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.feature_choices_v1(p_workspace uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_flags jsonb;
begin
  perform public.command_actor(p_workspace, 'manageConfiguration', null, 'only an owner sees who chose the features');
  select public.resolved_feature_flags(coalesce(feature_flags, '{}'::jsonb)) into v_flags
    from public.workspaces where id = p_workspace;
  return jsonb_build_object('choices', (
    select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'key', c.key, 'on', v_flags -> c.key, 'at', c.created_datetime, 'source', c.source ->> 'source',
             'place', c.source ->> 'place', 'kind', c.source ->> 'kind', 'name', c.source ->> 'name',
             'version', coalesce(c.source -> 'version', c.source -> 'profile_version'),
             'by', case when c.source ->> 'source' = 'by_hand'
                         and (c.actor_user_id = auth.uid() or public.has_permission(p_workspace, 'manageMembers'))
                        then (select nullif(p.display_name, '') from public.profiles p
                               where p.id = c.actor_user_id
                                 and exists (select 1 from public.members m
                                              where m.workspace_id = p_workspace and m.user_id = p.id
                                                and m.status in ('active', 'paused'))) end)) order by c.key), '[]'::jsonb)
      from (select distinct on (k.key) k.key, k.value, e.created_datetime, e.source, e.actor_user_id
              from public.configuration_choice_events e cross join lateral jsonb_each(e.changed) k
             where e.workspace_id = p_workspace and e.stage = 'flags' and e.outcome = 'applied'
             order by k.key, e.place desc) c
     where v_flags ? c.key and coalesce(nullif(c.value -> 'after', 'null'::jsonb), v_flags -> c.key) = v_flags -> c.key));
end $function$
