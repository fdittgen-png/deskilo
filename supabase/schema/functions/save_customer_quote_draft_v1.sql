-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_customer_quote_draft_v1(p_workspace_id uuid, p_quote_id uuid, p_expected_version integer, p_subject uuid, p_issued_on date, p_valid_until date, p_buyer_reference text, p_purchase_order text, p_notes text, p_lines jsonb, p_header jsonb DEFAULT NULL::jsonb, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_lines jsonb;
  v_header jsonb;
  v_wanted date;
  v_on date;
  v_until date;
  v_default integer;
  v_max integer;
  v_chk text[];
  v_answer jsonb;
begin
  v_actor := public.customer_quote_actor(p_workspace_id);
  -- a new quote sent again under its id is the quote of the first time; a saved one has its version
  if p_request_id is not null and p_quote_id is null then
    v_answer := public.command_request_begin(p_workspace_id, p_request_id, 'customer_quote_draft',
      md5(jsonb_build_array(auth.uid(), p_subject, p_issued_on, p_valid_until, p_buyer_reference, p_purchase_order, p_notes, p_lines, p_header)::text));
    if v_answer is not null then return v_answer; end if;
  end if;
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  v_lines := public.customer_quote_lines_clean(p_lines);
  v_header := public.document_vat_id_clean(p_workspace_id, p_subject, public.customer_quote_header_clean(p_workspace_id, p_header));
  v_on := coalesce(p_issued_on, public.workspace_today(p_workspace_id));
  -- the business's own validity: the registry's default is the fallback
  v_max := (public.setting_value(p_workspace_id, 'quotes.max_validity_days') #>> '{}')::int;
  v_default := least((public.setting_value(p_workspace_id, 'quotes.default_validity_days') #>> '{}')::int, v_max);
  v_until := coalesce(p_valid_until, v_on + v_default);
  if v_until < v_on or v_until > v_on + v_max then
    raise exception 'the validity is out of range' using errcode = 'DKQ06', detail = 'valid_until';
  end if;
  if p_quote_id is not null then
    select * into v_q from public.customer_quotes
     where id = p_quote_id and workspace_id = p_workspace_id for update;
    if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
    if v_q.subject_member_id is distinct from p_subject then
      raise exception 'a quote keeps its customer' using errcode = 'DKQ03';
    end if;
    select * into v_rev from public.customer_quote_revisions r
     where r.quote_id = v_q.id and r.status = 'draft' order by r.revision desc limit 1 for update;
    if v_rev.id is null then
      raise exception 'no draft revision: amend the quote first' using errcode = 'DKQ03';
    end if;
    if v_rev.draft_version is distinct from p_expected_version then
      raise exception 'the draft changed since it was read' using errcode = 'DKQ02';
    end if;
  end if;
  -- no header sent keeps the stored one, so a save of an app that knows no header loses no key; a header sent is merged
  -- key by key, and a key sent as null is removed
  v_header := case when p_header is null then coalesce(v_rev.header, '{}'::jsonb)
                   else (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
                           from jsonb_each(coalesce(v_rev.header, '{}'::jsonb) || v_header) e
                          where e.value <> 'null'::jsonb) end;
  -- a new quote that does not name how its goods change hands takes the business's way; named as null it stays unsaid
  if p_quote_id is null and (p_header ? 'delivery_mode') is not true then
    v_header := public.document_handover_defaults(p_workspace_id, 'sales') || v_header;
  end if;
  v_header := public.document_addresses_set(p_workspace_id, p_subject, v_header);
  -- the quote's day wanted replaces its lines' days, as an order's does
  v_wanted := public.document_day(v_header ->> 'requested_on');
  if v_wanted < v_on then
    raise exception 'the day wanted is before the quote''s date' using errcode = 'DKQ06', detail = 'requested_on';
  end if;
  if v_wanted > public.document_day_latest(v_on) then
    raise exception 'the day wanted is too far from the quote''s date' using errcode = 'DKQ06', detail = 'requested_on';
  end if;
  v_lines := public.document_lines_dated(p_lines, v_lines, coalesce(v_rev.lines, '[]'::jsonb), v_wanted, v_on);
  -- a line's own day has the same limit, and each line past it is named
  select array_agg('line_' || i || '_requested_on' order by i) into v_chk
    from jsonb_array_elements(v_lines) with ordinality t(e, i)
   where public.document_day(e ->> 'requested_on') > public.document_day_latest(v_on);
  if cardinality(v_chk) > 0 then
    raise exception 'a line is wanted too far from the quote''s date' using errcode = 'DKQ06',
      detail = array_to_string(v_chk, ',');
  end if;
  v_lines := public.document_line_addresses_set(p_workspace_id, p_subject, p_lines, v_lines, v_rev.lines, v_header);
  -- every line that is not a typed price takes the configured one on the quote's date
  v_lines := public.document_lines_priced(p_workspace_id, p_subject, p_lines, v_lines, coalesce(v_rev.lines, '[]'::jsonb),
                                          v_on, null, null, null);
  v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, coalesce(v_rev.lines, '[]'::jsonb));
  if cardinality(v_chk) > 0 then
    raise exception 'the quote is not complete' using errcode = 'DKQ06', detail = array_to_string(v_chk, ',');
  end if;
  -- the charges come last: until here every step finds a line by its place in what was sent
  v_lines := public.document_charges_set(p_workspace_id, p_subject, p_lines, v_lines, v_rev.lines, v_header, v_on, null, null);
  if p_quote_id is null then
    insert into public.customer_quotes (workspace_id, subject_member_id)
    values (p_workspace_id, p_subject) returning * into v_q;
    insert into public.customer_quote_revisions
      (quote_id, workspace_id, revision, issued_on, valid_until, buyer_reference, purchase_order, notes, lines, header)
    values (v_q.id, p_workspace_id, 1, v_on, v_until, coalesce(btrim(p_buyer_reference), ''),
            coalesce(btrim(p_purchase_order), ''), coalesce(btrim(p_notes), ''), v_lines, v_header)
    returning * into v_rev;
    -- the series exists before the first number, so the owner may set it first
    insert into public.number_sequences (workspace_id, journal, prefix, date_part, reset)
    select p_workspace_id, 'quote', d.prefix, d.date_part, d.reset
      from public.number_sequence_defaults('quote') d
    on conflict (workspace_id, journal) do nothing;
  else
    update public.customer_quote_revisions set
      issued_on = v_on, valid_until = v_until,
      buyer_reference = coalesce(btrim(p_buyer_reference), ''),
      purchase_order = coalesce(btrim(p_purchase_order), ''),
      notes = coalesce(btrim(p_notes), ''), lines = v_lines, header = v_header,
      draft_version = draft_version + 1
     where id = v_rev.id returning * into v_rev;
  end if;
  v_answer := jsonb_build_object('quote_id', v_q.id, 'revision', v_rev.revision, 'version', v_rev.draft_version,
                                 'missing', to_jsonb(public.document_lines_missing(p_workspace_id, v_rev.lines)));
  if p_request_id is not null and p_quote_id is null then
    perform public.command_request_end(p_workspace_id, p_request_id, v_answer);
  end if;
  return v_answer;
end
$function$
