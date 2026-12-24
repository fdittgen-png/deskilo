-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_visibility_network_v1()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_me uuid := auth.uid();
begin
  perform public.mcp_require_native();
  return jsonb_build_object(
    'home', public.personal_home_descriptor(),
    'fields', (select jsonb_object_agg(f, jsonb_build_object(
                 'audience', public.account_audience_of(v_me, f),
                 'workspace_refs', coalesce((select jsonb_agg(s.workspace_network_id order by s.workspace_network_id)
                                               from public.account_field_audience_spaces s
                                              where s.user_id = v_me and s.field = f), '[]'::jsonb)))
                 from unnest(array['identity', 'about', 'contact_channels', 'presence', 'busy_times']) f),
    'reachability', jsonb_build_object(
                 'audience', public.account_audience_of(v_me, 'reachability'),
                 'workspace_refs', coalesce((select jsonb_agg(s.workspace_network_id order by s.workspace_network_id)
                                               from public.account_field_audience_spaces s
                                              where s.user_id = v_me and s.field = 'reachability'), '[]'::jsonb)),
    'about', coalesce((select jsonb_build_object('profession', a.profession, 'bio', a.bio)
                         from public.account_about a where a.user_id = v_me),
                      jsonb_build_object('profession', '', 'bio', '')));
end;
$function$
