-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_customer_order_draft_v1(p_workspace_id uuid, p_order_id uuid, p_expected_version integer, p_subject uuid, p_ordered_on date, p_requested_on date, p_buyer_reference text, p_notes text, p_lines jsonb, p_header jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_lines jsonb;
  v_header jsonb;
  v_on date;
  v_chk text[];
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  v_lines := public.customer_quote_lines_clean(p_lines);
  v_header := public.customer_order_header_clean(p_workspace_id, p_header);
  -- the order's contact is one of its customer's, copied as it stands, or a person typed
  v_header := public.customer_order_contact_set(p_workspace_id, p_subject, v_header);
  -- the order has one currency: a line naming its own is refused, even when it names the order's; the lines were
  -- cleaned above, so they are an array
  v_chk := array(select 'line_' || x.pos || '_currency' from jsonb_array_elements(p_lines) with ordinality x(e, pos)
                  where jsonb_typeof(x.e) = 'object' and x.e ? 'currency' order by x.pos);
  if cardinality(v_chk) > 0 then
    raise exception 'an order line has no currency of its own' using errcode = 'DKQ06', detail = array_to_string(v_chk, ',');
  end if;
  v_on := coalesce(p_ordered_on, public.workspace_today(p_workspace_id));
  if p_requested_on is not null and (p_requested_on < v_on or p_requested_on > v_on + 366) then
    raise exception 'the delivery date is out of range' using errcode = 'DKQ06', detail = 'requested_on';
  end if;
  if p_order_id is null then
    v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, '[]'::jsonb);
    if cardinality(v_chk) > 0 then
      raise exception 'the order is not complete' using errcode = 'DKQ06', detail = array_to_string(v_chk, ',');
    end if;
    insert into public.customer_orders (workspace_id, subject_member_id)
    values (p_workspace_id, p_subject) returning * into v_o;
    -- what the customer gives fills only the keys the save does not name: a key named as null says "none" and keeps
    -- the customer's out; the nulls are then dropped, as every save drops them
    insert into public.customer_order_revisions
      (order_id, workspace_id, revision, ordered_on, requested_on, buyer_reference, notes, lines, header)
    values (v_o.id, p_workspace_id, 1, v_on, p_requested_on, coalesce(btrim(p_buyer_reference), ''),
            coalesce(btrim(p_notes), ''), v_lines,
            (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
               from jsonb_each((public.customer_order_header_defaults(p_workspace_id, p_subject)
                                - array(select jsonb_object_keys(v_header))) || v_header) e
              where e.value <> 'null'::jsonb))
    returning * into v_rev;
    -- the series exists before the first number, so the owner may set it first
    insert into public.number_sequences (workspace_id, journal, prefix, date_part, reset)
    select p_workspace_id, 'order', d.prefix, d.date_part, d.reset
      from public.number_sequence_defaults('order') d
    on conflict (workspace_id, journal) do nothing;
  else
    select * into v_o from public.customer_orders
     where id = p_order_id and workspace_id = p_workspace_id for update;
    if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
    if v_o.subject_member_id is distinct from p_subject then
      raise exception 'an order keeps its customer' using errcode = 'DKQ03';
    end if;
    select * into v_rev from public.customer_order_revisions r
     where r.order_id = v_o.id and r.status = 'draft' order by r.revision desc limit 1 for update;
    if v_rev.id is null then
      raise exception 'no draft revision: amend the order first' using errcode = 'DKQ03';
    end if;
    if v_rev.draft_version is distinct from p_expected_version then
      raise exception 'the draft changed since it was read' using errcode = 'DKQ02';
    end if;
    v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, v_rev.lines);
    if cardinality(v_chk) > 0 then
      raise exception 'the order is not complete' using errcode = 'DKQ06', detail = array_to_string(v_chk, ',');
    end if;
    update public.customer_order_revisions set
      ordered_on = v_on, requested_on = p_requested_on,
      buyer_reference = coalesce(btrim(p_buyer_reference), ''),
      notes = coalesce(btrim(p_notes), ''), lines = v_lines,
      -- no header sent keeps the stored one, so a save of an app that knows no header loses no key a newer app wrote;
      -- a header sent is merged key by key, and a key sent as null is removed
      header = case when p_header is null then v_rev.header
                    else (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
                            from jsonb_each(v_rev.header || v_header) e where e.value <> 'null'::jsonb) end,
      draft_version = draft_version + 1
     where id = v_rev.id returning * into v_rev;
  end if;
  -- every save states the draft's currency, so a draft never leaves it to be guessed
  v_rev := public.customer_order_currency_set(p_workspace_id, v_o, v_rev);
  -- the kind is the order's own: its keys are written on the order, never kept in the revision's header
  v_o := public.customer_order_type_set(p_workspace_id, v_o, p_header, v_lines);
  return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision, 'version', v_rev.draft_version);
end;
$function$
