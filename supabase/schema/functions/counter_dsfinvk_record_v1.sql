-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_dsfinvk_record_v1(p_workspace_id uuid, p_from date, p_to date, p_versions text[], p_sha256 text, p_bytes bigint, p_files integer, p_provider_export boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_row public.counter_fiscal_exports;
  v_repeated boolean;
begin
  v_me := public.counter_dsfinvk_exporter(p_workspace_id);
  if p_from is null or p_to is null or p_to < p_from or coalesce(p_sha256, '') !~ '^[0-9a-f]{64}$'
     or coalesce(p_bytes, -1) < 0 or coalesce(p_files, -1) < 0 or coalesce(cardinality(p_versions), 0) = 0
     or exists (select 1 from unnest(p_versions) v where v not in ('2.4', '3.0')) then
    perform public.refuse('DKL02', '{"reason": "export_record"}'::jsonb, 'an export is recorded with its period, versions and fingerprint');
  end if;
  select exists (select 1 from public.counter_fiscal_exports x where x.workspace_id = p_workspace_id and x.period_from = p_from
                   and x.period_to = p_to and x.sha256 = p_sha256) into v_repeated;
  insert into public.counter_fiscal_exports (workspace_id, format_id, versions, period_from, period_to, sha256, byte_count,
                                             file_count, provider_export, exported_by_member_id)
  values (p_workspace_id, 'dsfinvk', p_versions, p_from, p_to, p_sha256, p_bytes, p_files, coalesce(p_provider_export, false), v_me)
  returning * into v_row;
  return jsonb_build_object('export_id', v_row.id, 'exported_at', v_row.exported_at, 'repeated', v_repeated);
end;
$function$
