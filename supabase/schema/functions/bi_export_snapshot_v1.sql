-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bi_export_snapshot_v1(p_workspace_id uuid, p_requests jsonb, p_report_id uuid, p_report_revision integer, p_format text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_view public.bi_views;
  v_allowed text[];
  v_metric text;
  v_limit int;
  v_answer jsonb;
  v_hash text;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'viewAnalytics')
     or not public.has_permission(p_workspace_id, 'exportData') then
    raise exception 'only someone who reads this workspace''s analytics and may export its data exports them'
      using errcode = '42501';
  end if;
  if p_format is null or p_format not in ('pdf', 'csv', 'xlsx') then
    raise exception 'an export is a pdf, a csv or a workbook' using errcode = '22023';
  end if;
  if not public.feature_effective(p_workspace_id,
                                  case when p_format = 'pdf' then 'pdfExport' else 'dataExport' end) then
    raise exception 'this export is switched off in this workspace' using errcode = '0A000';
  end if;
  if p_requests is null or jsonb_typeof(p_requests) <> 'array' or jsonb_array_length(p_requests) < 1 then
    raise exception 'an export asks at least one figure' using errcode = '22023';
  end if;
  v_limit := public.bi_batch_limit(p_workspace_id);
  if jsonb_array_length(p_requests) > v_limit then
    raise exception 'an export carries at most % figures; narrow the report', v_limit
      using errcode = '54000';
  end if;
  -- A saved report: one the caller may read, at the revision they opened,
  -- asking only the figures it holds as this reader receives it.
  if p_report_id is not null then
    select * into v_view from public.bi_views
     where id = p_report_id and workspace_id = p_workspace_id
       and (scope = 'workspace' or user_id = auth.uid());
    if v_view.id is null then
      raise exception 'not a report you may read here' using errcode = '42501';
    end if;
    if p_report_revision is distinct from v_view.revision then
      raise exception 'stale report: it was saved again since you opened it' using errcode = '40001';
    end if;
    v_allowed := array(select public.bi_definition_metrics(
                   public.bi_definition_for_reader(p_workspace_id, v_view.definition)));
  end if;
  for v_metric in select distinct coalesce(case when jsonb_typeof(r) = 'object' then r ->> 'metric_id' end, '')
                    from jsonb_array_elements(p_requests) r loop
    if public.kpi_registry() -> v_metric is null then
      raise exception 'an export asks registered figures only' using errcode = '22023';
    end if;
    if not public.bi_metric_readable(p_workspace_id, v_metric) then
      raise exception 'an export holds only figures its reader may read' using errcode = '42501';
    end if;
    if p_report_id is not null and not (v_metric = any (v_allowed)) then
      raise exception 'an export of a report asks only that report''s figures' using errcode = '42501';
    end if;
  end loop;
  -- The existing query authority answers; a refusal of the reader refuses
  -- the whole export.
  v_answer := public.bi_query_batch_v1(p_workspace_id, p_requests);
  v_hash := encode(sha256(convert_to((v_answer -> 'results')::text, 'UTF8')), 'hex');
  insert into public.bi_export_evidence (workspace_id, user_id, report_id, report_revision, format,
                                         filter_fingerprint, result_hash, requests, computed_at)
  values (p_workspace_id, auth.uid(), p_report_id, v_view.revision, p_format,
          md5(p_requests::text), v_hash, jsonb_array_length(p_requests),
          (v_answer ->> 'computed_at')::timestamptz);
  return v_answer || jsonb_build_object(
    'workspace_id', p_workspace_id, 'format', p_format, 'hash', v_hash,
    'report_id', p_report_id, 'report_revision', v_view.revision);
end;
$function$
