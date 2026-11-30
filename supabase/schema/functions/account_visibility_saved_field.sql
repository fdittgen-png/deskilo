-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.account_visibility_saved_field(p_user uuid, p_field text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  return jsonb_build_object(
    'audience', public.account_audience_of(p_user, p_field),
    'workspace_refs', coalesce((select jsonb_agg(s.workspace_network_id
                                                 order by s.workspace_network_id collate "C")
                                  from public.account_field_audience_spaces s
                                 where s.user_id = p_user and s.field = p_field), '[]'::jsonb));
end;
$function$
