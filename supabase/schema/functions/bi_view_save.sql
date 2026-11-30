-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bi_view_save(p_workspace_id uuid, p_id uuid, p_scope text, p_name text, p_definition jsonb, p_expected_revision integer, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.bi_views;
  v_digest text;
  v_metric text;
  v_known jsonb;
begin
  perform public.bi_views_gate(p_workspace_id);
  -- The same request, by the same person, with the same write, is answered
  -- once more; the same id with another write is refused.
  v_digest := md5(jsonb_build_array(auth.uid(), p_id, p_scope, btrim(coalesce(p_name, '')),
                                    p_definition, p_expected_revision)::text);
  if p_request_id is not null then
    select * into v from public.bi_views
     where workspace_id = p_workspace_id and last_request_id = p_request_id for update;
    if v.id is not null then
      if v.last_request_digest is distinct from v_digest then
        raise exception 'this request already saved something else' using errcode = '22023';
      end if;
      return public.bi_view_json(v);
    end if;
  end if;
  if p_scope is null or p_scope not in ('private', 'workspace') then
    raise exception 'a view is private or the workspace''s' using errcode = '22023';
  end if;
  if p_scope = 'workspace' and not public.bi_views_team_writer(p_workspace_id) then
    raise exception 'only someone who manages the workspace or designs its documents shares a view'
      using errcode = '42501';
  end if;
  if p_name is null or char_length(btrim(p_name)) not between 1 and 80 then
    raise exception 'a view has a name of 1 to 80 characters' using errcode = '22023';
  end if;
  if not public.bi_definition_valid(p_definition) then
    raise exception 'the view definition is not a valid analysis definition' using errcode = '22023';
  end if;
  if p_definition -> 'v' = '2'::jsonb then
    -- A report is written only while the designer is on in this workspace,
    -- within the space's limits (the platform guards are bi_report_valid's).
    if not public.feature_effective(p_workspace_id, 'biReportDesigner') then
      raise exception 'the report designer is off in this workspace' using errcode = '0A000';
    end if;
    if jsonb_array_length(p_definition -> 'pages')
         > coalesce((public.setting_value(p_workspace_id, 'bi.report_max_pages') #>> '{}')::int, 4)
       or (select count(*) from jsonb_array_elements(p_definition -> 'pages') pg,
                                jsonb_array_elements(coalesce(pg -> 'visuals', '[]'::jsonb)) x)
         > coalesce((public.setting_value(p_workspace_id, 'bi.report_max_visuals') #>> '{}')::int, 24)
       or octet_length(p_definition::text)
         > coalesce((public.setting_value(p_workspace_id, 'bi.report_max_bytes') #>> '{}')::int, 65536) then
      raise exception 'the report is over this space''s limits' using errcode = '22023';
    end if;
    if not exists (select 1 from jsonb_object_keys(public.kpi_registry()) k
                    where public.bi_metric_readable(p_workspace_id, k)) then
      raise exception 'a report needs a figure its author may read' using errcode = '42501';
    end if;
  end if;
  -- Every figure: registered, at its current version, readable by the writer.
  for v_metric in select m from public.bi_definition_metrics(p_definition) m loop
    v_known := public.kpi_registry() -> v_metric;
    if v_known is null then
      raise exception 'unknown metric %', v_metric using errcode = '22023';
    end if;
    if (p_definition -> 'v' = '1'::jsonb
        and coalesce((p_definition -> 'metrics' ->> v_metric)::int, 1) <> (v_known ->> 'version')::int)
       or (p_definition -> 'v' = '2'::jsonb and exists (
             select 1 from jsonb_array_elements(p_definition -> 'pages') pg,
                           jsonb_array_elements(coalesce(pg -> 'visuals', '[]'::jsonb)) x
              where x ->> 'metricId' = v_metric
                and (x ->> 'metricVersion')::int <> (v_known ->> 'version')::int)) then
      raise exception 'metric % is at another version here', v_metric using errcode = '0A000';
    end if;
    if not public.bi_metric_readable(p_workspace_id, v_metric) then
      raise exception 'a view holds only figures its writer may read' using errcode = '42501';
    end if;
  end loop;
  if p_id is null then
    if coalesce(p_expected_revision, -1) <> 0 then
      raise exception 'stale view' using errcode = '40001';
    end if;
    insert into public.bi_views (workspace_id, user_id, scope, name, definition,
                                 last_request_id, last_request_digest)
    values (p_workspace_id, auth.uid(), p_scope, btrim(p_name), p_definition,
            p_request_id, case when p_request_id is not null then v_digest end)
    returning * into v;
  else
    select * into v from public.bi_views
     where id = p_id and workspace_id = p_workspace_id for update;
    if v.id is null
       or (v.scope = 'private' and v.user_id <> auth.uid())
       or (v.scope = 'workspace' and not public.bi_views_team_writer(p_workspace_id)) then
      raise exception 'not a view you may change' using errcode = '42501';
    end if;
    if v.scope <> p_scope then
      raise exception 'a view keeps its scope; save a copy instead' using errcode = '22023';
    end if;
    -- A writer who was not shown every figure cannot keep the others.
    if exists (select 1 from public.bi_definition_metrics(v.definition) m
                where not public.bi_metric_readable(p_workspace_id, m)) then
      raise exception 'this view holds figures you may not read; save a copy instead'
        using errcode = '42501';
    end if;
    if coalesce(p_expected_revision, -1) <> v.revision then
      raise exception 'stale view: someone saved it since you read it' using errcode = '40001';
    end if;
    -- An older writer never erases a report it cannot read.
    if v.definition -> 'v' = '2'::jsonb and p_definition -> 'v' <> '2'::jsonb then
      raise exception 'this view is a report; a version-1 writer cannot overwrite it'
        using errcode = '0A000';
    end if;
    update public.bi_views
       set name = btrim(p_name), definition = p_definition, revision = v.revision + 1,
           last_request_id = p_request_id,
           last_request_digest = case when p_request_id is not null then v_digest end
     where id = v.id
     returning * into v;
  end if;
  return public.bi_view_json(v);
end;
$function$
