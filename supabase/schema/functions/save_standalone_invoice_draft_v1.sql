-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_standalone_invoice_draft_v1(p_workspace_id uuid, p_draft_id uuid, p_expected_revision integer, p_subject uuid, p_service_date date, p_due_on date, p_buyer_reference text, p_purchase_order text, p_lines jsonb, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_draft public.standalone_invoice_drafts;
  v_lines jsonb;
  v_chk text[];
  v_rentals jsonb;
  v_done jsonb;
begin
  v_actor := public.issuing_member(p_workspace_id);

  if not public.feature_effective(p_workspace_id, 'standaloneInvoicing') then
    raise exception 'invoice_essentials_missing'
      using errcode = 'DKI01', detail = 'invoice_feature_disabled';
  end if;
  -- a new draft sent again under its id is the draft of the first time, as it stands now; a saved one has its revision
  if p_request_id is not null and p_draft_id is null then
    v_done := public.command_request_begin(p_workspace_id, p_request_id, 'standalone_invoice_draft',
      md5(jsonb_build_array(auth.uid(), p_subject, p_service_date, p_due_on, p_buyer_reference, p_purchase_order, p_lines)::text));
    if v_done is not null then
      select * into v_draft from public.standalone_invoice_drafts d
       where d.id = (v_done ->> 'draft_id')::uuid and d.workspace_id = p_workspace_id;
      if v_draft.id is null then
        raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'draft_unknown';
      end if;
      return jsonb_build_object('draft_id', v_draft.id, 'revision', v_draft.revision, 'lines', v_draft.lines, 'replayed', true);
    end if;
  end if;
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  if p_lines is null or jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) > 100 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'lines';
  end if;
  if char_length(coalesce(p_buyer_reference, '')) > 120 or char_length(coalesce(p_purchase_order, '')) > 120 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'buyer_reference';
  end if;
  select coalesce(jsonb_agg(
           case when jsonb_typeof(e) <> 'object' then e
                when e ? 'line_id' and (e ->> 'line_id') ~ '^[0-9a-fA-F-]{36}$' then e
                else e || jsonb_build_object('line_id', gen_random_uuid()) end
           order by o), '[]'::jsonb)
    into v_lines from (select case when l ->> 'supply' = 'goods' then l - 'sells' else l end, n
                         from jsonb_array_elements(p_lines) with ordinality s(l, n)) t(e, o);
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  -- a line of a rental says what its charge says, whatever the caller sent
  v_rentals := public.rental_charge_lines(p_workspace_id, p_subject, v_lines);
  if jsonb_array_length(v_rentals -> 'missing') > 0 then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01',
      detail = array_to_string(array(select jsonb_array_elements_text(v_rentals -> 'missing')), ',');
  end if;
  v_lines := v_rentals -> 'lines';
  if p_draft_id is null then
    v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, '[]'::jsonb)
             || public.document_lines_variants_open(p_workspace_id, v_lines);
    if cardinality(v_chk) > 0 then
      raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = array_to_string(v_chk, ',');
    end if;
    insert into public.standalone_invoice_drafts
      (workspace_id, subject_member_id, service_date, due_on, buyer_reference, purchase_order, lines)
    values (p_workspace_id, p_subject, p_service_date, p_due_on,
            coalesce(p_buyer_reference, ''), coalesce(p_purchase_order, ''), v_lines)
    returning * into v_draft;
    if p_request_id is not null then
      perform public.command_request_end(p_workspace_id, p_request_id, jsonb_build_object('draft_id', v_draft.id));
    end if;
  else
    select * into v_draft from public.standalone_invoice_drafts d
     where d.id = p_draft_id and d.workspace_id = p_workspace_id for update;
    if v_draft.id is null then
      raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'draft_unknown';
    end if;
    if v_draft.status <> 'draft' then
      raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'draft_closed';
    end if;
    if v_draft.revision is distinct from p_expected_revision then
      raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'draft_stale';
    end if;
    v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, v_draft.lines)
             || public.document_lines_variants_open(p_workspace_id, v_lines);
    if cardinality(v_chk) > 0 then
      raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = array_to_string(v_chk, ',');
    end if;
    update public.standalone_invoice_drafts
       set subject_member_id = p_subject, service_date = p_service_date, due_on = p_due_on,
           buyer_reference = coalesce(p_buyer_reference, ''), purchase_order = coalesce(p_purchase_order, ''),
           lines = v_lines, revision = revision + 1
     where id = v_draft.id returning * into v_draft;
  end if;
  return jsonb_build_object('draft_id', v_draft.id, 'revision', v_draft.revision, 'lines', v_draft.lines);
end $function$
