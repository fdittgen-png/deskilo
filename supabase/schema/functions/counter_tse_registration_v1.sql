-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_registration_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.counter_dsfinvk_exporter(p_workspace_id);
  return jsonb_build_object(
    'business', (select jsonb_build_object('name', w.name,
        'street', coalesce(public.setting_value(p_workspace_id, 'workspace.street') #>> '{}', ''),
        'postal_code', coalesce(public.setting_value(p_workspace_id, 'workspace.postal_code') #>> '{}', ''),
        'city', coalesce(public.setting_value(p_workspace_id, 'workspace.city') #>> '{}', ''),
        'vat_id', coalesce(public.setting_value(p_workspace_id, 'workspace.vat_id') #>> '{}', ''))
      from public.workspaces w where w.id = p_workspace_id),
    'tills', coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'active', t.active,
        'created_at', t.created_datetime, 'ended_at', case when not t.active then t.modified_datetime end)
        order by t.created_datetime, t.id)
      from public.counter_tills t where t.workspace_id = p_workspace_id), '[]'::jsonb),
    'tse', public.counter_tse_units(p_workspace_id, 'infinity'::timestamptz),
    'certifications', coalesce((select jsonb_agg(jsonb_build_object('reference', e.reference, 'binding', e.binding,
        'recorded_at', e.recorded_at) order by e.recorded_at)
      from public.counter_evidence e where e.workspace_id = p_workspace_id and e.kind = 'tse_certification'), '[]'::jsonb));
end;
$function$
