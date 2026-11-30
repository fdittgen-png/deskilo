-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_provenance(p_workspace_id uuid, p_kind text, p_result_id uuid, p_issuer jsonb, p_declared jsonb, p_artifacts jsonb, p_rule_revision jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_mod jsonb := public.provenance_modules() -> p_kind;
begin
  if v_mod is null then
    raise exception 'unknown provenance kind %', p_kind using errcode = '22023';
  end if;
  if pg_column_size(coalesce(p_declared, '{}'::jsonb)) > 4096 then
    raise exception 'the declared provenance is too large' using errcode = '22023';
  end if;
  insert into public.provenance_envelopes
    (workspace_id, result_kind, result_id, module_id, module_version, input_schema,
     rule_revision, issuer, declared, artifacts)
  values (p_workspace_id, p_kind, p_result_id, v_mod ->> 'module_id', v_mod ->> 'module_version',
          v_mod ->> 'input_schema', coalesce(p_rule_revision, '{"status": "unknown"}'::jsonb),
          coalesce(p_issuer, '{}'::jsonb), public.provenance_clip_declared(p_declared),
          coalesce(p_artifacts, '{}'::jsonb))
  on conflict (result_kind, result_id) do nothing;
end;
$function$
