-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.provenance_envelope_v1(p_workspace_id uuid, p_kind text, p_result_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e public.provenance_envelopes;
begin
  perform public.accounting_connector_member(p_workspace_id, 'read');
  select * into e from public.provenance_envelopes
   where workspace_id = p_workspace_id and result_kind = p_kind and result_id = p_result_id;
  if e.result_id is null then
    return jsonb_build_object('status', 'legacy_unknown');
  end if;
  return jsonb_build_object('status', 'recorded', 'result_kind', e.result_kind, 'result_id', e.result_id,
    'module_id', e.module_id, 'module_version', e.module_version, 'input_schema', e.input_schema,
    'rule_revision', e.rule_revision, 'issuer', e.issuer, 'declared', e.declared,
    'artifacts', e.artifacts, 'produced_at', e.produced_at);
end;
$function$
