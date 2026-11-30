-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.capability_states_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.accounting_connector_member(p_workspace_id, 'read');
  return jsonb_build_array((
    select jsonb_build_object(
      'key', 'accountingConnectors',
      'state', coalesce(s.state, case when public.feature_effective(p_workspace_id, 'accountingConnectors')
                                      then 'active' else 'servicing' end),
      'derived', s.state is null,
      'reason', coalesce(s.reason, ''),
      'changed_at', s.changed_at)
    from (select 1) one
    left join public.capability_states s
      on s.workspace_id = p_workspace_id and s.capability_key = 'accountingConnectors'));
end;
$function$
