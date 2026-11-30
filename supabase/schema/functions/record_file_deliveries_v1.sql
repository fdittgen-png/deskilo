-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_file_deliveries_v1(p_workspace_id uuid, p_target_id text, p_issuer_site_id uuid, p_book_export_id uuid, p_documents jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.accounting_connector_actor(p_workspace_id, 'exportData');
  x public.book_exports;
  v_doc jsonb;
  v_identity text;
  v_kind text;
  v_id uuid;
  v_day date;
  d public.accounting_deliveries;
  v_sha text;
  v_created int := 0;
  v_unchanged int := 0;
  v_changed int := 0;
  v_new uuid;
begin
  select * into x from public.book_exports e where e.id = p_book_export_id and e.workspace_id = p_workspace_id;
  if x.id is null then raise exception 'unknown export of this space' using errcode = 'DKA03'; end if;
  if x.format_id <> btrim(p_target_id) then
    raise exception 'the export was written for another target' using errcode = 'DKA03';
  end if;
  if not exists (select 1 from public.sites s where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id) then
    raise exception 'the issuer is not a site of this space' using errcode = 'DKA03';
  end if;
  if jsonb_typeof(p_documents) is distinct from 'array' then
    raise exception 'the documents are a list' using errcode = 'DKA03';
  end if;
  for v_doc in select value from jsonb_array_elements(p_documents) loop
    v_sha := lower(v_doc ->> 'sha256');
    -- typed before they name an identity: one uuid, one day, however written
    v_kind := btrim(v_doc ->> 'kind');
    v_id := (v_doc ->> 'id')::uuid;
    v_day := (v_doc ->> 'date')::date;
    v_identity := 'f:' || x.format_id || ':' || p_issuer_site_id || ':' || v_kind || ':' || v_id || ':' || v_day;
    -- the latest generation of the document's delivery
    select * into d from public.accounting_deliveries
     where workspace_id = p_workspace_id
       and (identity_key = v_identity or identity_key like v_identity || ':%')
     order by generation desc limit 1 for update;
    if d.id is not null and d.payload_sha256 = v_sha then
      v_unchanged := v_unchanged + 1;
      continue;
    end if;
    insert into public.accounting_deliveries
      (workspace_id, issuer_site_id, target_id, book_export_id, identity_key, idempotency_key,
       period_from, period_to, document_kind, document_id, document_number, event_date,
       payload_sha256, status, generation, recorded_by_member_id)
    values (p_workspace_id, p_issuer_site_id, x.format_id, x.id,
            case when d.id is null then v_identity else v_identity || ':' || (d.generation + 1) end,
            public.accounting_idempotency_key(v_identity), x.period_from, x.period_to,
            v_kind, v_id, coalesce(v_doc ->> 'number', ''), v_day, v_sha, 'generated',
            coalesce(d.generation + 1, 1), v_me)
    returning id into v_new;
    -- #3336 -- the delivery refers to the export it was written from and
    -- carries its own digest; a changed file is a new generation, a new row
    perform public.record_provenance(p_workspace_id, 'file_delivery', v_new,
      jsonb_build_object('book_export_id', x.id, 'target_id', x.format_id,
                         'issuer_site_id', p_issuer_site_id, 'recorded_by_member_id', v_me),
      '{}'::jsonb,
      jsonb_build_object('sha256', v_sha, 'generation', coalesce(d.generation + 1, 1)));
    if d.id is null then v_created := v_created + 1; else v_changed := v_changed + 1; end if;
  end loop;
  return jsonb_build_object('created', v_created, 'unchanged', v_unchanged, 'changed', v_changed);
end;
$function$
