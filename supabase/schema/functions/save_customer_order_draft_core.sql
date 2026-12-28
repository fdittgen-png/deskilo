-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_customer_order_draft_core(p_workspace_id uuid, p_actor uuid, p_order_id uuid, p_expected_version integer, p_subject uuid, p_ordered_on date, p_requested_on date, p_buyer_reference text, p_notes text, p_lines jsonb, p_header jsonb DEFAULT NULL::jsonb, p_one_time_party jsonb DEFAULT NULL::jsonb, p_request_id uuid DEFAULT NULL::uuid)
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
  v_stored jsonb;
  v_discount_was numeric;
  v_header jsonb;
  v_on date;
  v_chk text[];
  v_party jsonb := nullif(p_one_time_party, 'null'::jsonb);
  v_made jsonb;
begin
  select * into v_actor from public.members m where m.id = p_actor;
  if v_party is not null then
    if public.feature_effective(p_workspace_id, 'oneTimeCustomers') is not true then
      raise exception 'one-time customers are not switched on in this business' using errcode = 'DKQ10';
    end if;
    if jsonb_typeof(v_party) <> 'object' then
      raise exception 'a one-time customer is a party of named fields' using errcode = 'DKQ06', detail = 'one_time_party';
    end if;
    if p_order_id is null then
      if p_subject is not null then
        raise exception 'an order names a customer or a one-time customer, not both' using errcode = 'DKQ06',
          detail = 'one_time_party';
      end if;
      -- the save's request id makes the customer once: a retry after a lost answer finds the same row; the order is
      -- then the customer's as though it had been named
      v_made := public.billing_customer_create_once(p_workspace_id, v_party, p_request_id);
      p_subject := (v_made ->> 'id')::uuid;
      update public.members set one_time = true
       where id = p_subject and workspace_id = p_workspace_id and status = 'customer' and not one_time
         and not coalesce((v_made ->> 'replayed')::boolean, false);
      -- the request already made its order: that order is the answer, as it was the first time
      select * into v_o from public.customer_orders where workspace_id = p_workspace_id and subject_member_id = p_subject;
      if v_o.id is not null then
        select * into v_rev from public.customer_order_revisions r
         where r.order_id = v_o.id order by r.revision desc limit 1;
        return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision, 'version', v_rev.draft_version,
                                  'currency', public.customer_order_revision_currency(v_rev), 'replayed', true,
                                  'missing', to_jsonb(public.document_lines_missing(p_workspace_id, v_rev.lines)));
      end if;
    elsif p_subject is null then
      -- a later save of the draft may send the party alone: the order names its customer
      select o.subject_member_id into p_subject from public.customer_orders o
       where o.id = p_order_id and o.workspace_id = p_workspace_id;
    end if;
  elsif p_order_id is null and exists (select 1 from public.members m
                                        where m.id = p_subject and m.workspace_id = p_workspace_id and m.one_time) then
    -- a customer met once has its one order until the seller keeps it
    raise exception 'a one-time customer is named by its own order only' using errcode = 'DKQ03',
      detail = 'one_time_customer';
  end if;
  perform public.standalone_invoice_subject(p_workspace_id, p_subject);
  v_lines := public.customer_quote_lines_clean(p_lines);
  v_header := public.customer_order_header_clean(p_workspace_id, p_header);
  -- the order's contact is one of its customer's, copied as it stands, or a person typed
  v_header := public.document_vat_id_clean(p_workspace_id, p_subject, public.customer_order_contact_set(p_workspace_id, p_subject, v_header));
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
    -- a new order's lines come from no quote line
    v_lines := public.customer_order_line_origins_kept(p_lines, v_lines, '[]'::jsonb);
    -- the order's day wanted replaces its lines' days
    v_lines := public.document_lines_dated(p_lines, v_lines, '[]'::jsonb, p_requested_on, v_on);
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
            public.document_addresses_set(p_workspace_id, p_subject,
              (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
                 from jsonb_each(((public.customer_order_header_defaults(p_workspace_id, p_subject)
                                   || public.document_handover_defaults(p_workspace_id,
                                        coalesce(p_header ->> 'order_type', 'sales')))
                                  - array(select jsonb_object_keys(v_header))) || v_header) e
                where e.value <> 'null'::jsonb)))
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
    v_stored := v_rev.lines;
    v_discount_was := (v_rev.header ->> 'discount_percent')::numeric;
    v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, v_rev.lines);
    -- each line keeps the quote line it came from, by its identity, whatever its number or place
    v_lines := public.customer_order_line_origins_kept(p_lines, v_lines, v_rev.lines);
    -- the order's day wanted replaces its lines' days; a line that sends none keeps the one stored for it
    v_lines := public.document_lines_dated(p_lines, v_lines, v_rev.lines, p_requested_on, v_on);
    if cardinality(v_chk) > 0 then
      raise exception 'the order is not complete' using errcode = 'DKQ06', detail = array_to_string(v_chk, ',');
    end if;
    if v_party is not null then
      -- the party is the order's to edit only while its customer is one-time and the order was never confirmed: from
      -- the first confirmation on, the customer's own rules apply
      if v_o.status <> 'draft' or not exists (select 1 from public.members m where m.id = p_subject and m.one_time) then
        raise exception 'this order may no longer change its customer''s party' using errcode = 'DKQ03',
          detail = 'one_time_customer';
      end if;
      -- a billing customer has a name or a company, checked on the cleaned party before it is written, as when it was
      -- made: the table's own check would answer first, and in words no screen reads
      perform public.billing_manage_guard(p_workspace_id);
      v_made := public.billing_party_clean(v_party);
      if coalesce(v_made ->> 'company', '') = '' and coalesce(v_made ->> 'first_name', '') = ''
         and coalesce(v_made ->> 'last_name', '') = '' then
        raise exception 'a billing customer needs a name or a company' using errcode = 'DKU03';
      end if;
      perform public.billing_party_save_v1(p_workspace_id, p_subject, v_party);
      -- the customer's own address was typed with this order, so the order's copy of it is taken again
      if v_rev.header #>> '{addresses,delivery,source}' = 'customer' then
        v_rev.header := v_rev.header || '{"addresses": {"delivery": {"source": "customer"}}}'::jsonb;
      end if;
      -- and so is each line's
      v_stored := (select jsonb_agg(case when e #>> '{delivery_address,source}' = 'customer'
                                         then e || '{"delivery_address": {"source": "customer"}}'::jsonb else e end order by i)
                     from jsonb_array_elements(v_stored) with ordinality t(e, i));
    end if;
    update public.customer_order_revisions set
      ordered_on = v_on, requested_on = p_requested_on,
      buyer_reference = coalesce(btrim(p_buyer_reference), ''),
      notes = coalesce(btrim(p_notes), ''), lines = v_lines,
      -- no header sent keeps the stored one, so a save of an app that knows no header loses no key a newer app wrote;
      -- a header sent is merged key by key, and a key sent as null is removed
      header = public.document_addresses_set(p_workspace_id, p_subject, case when p_header is null then v_rev.header
                    else (select coalesce(jsonb_object_agg(e.key, e.value), '{}'::jsonb)
                            from jsonb_each(v_rev.header || v_header) e where e.value <> 'null'::jsonb) end),
      draft_version = draft_version + 1
     where id = v_rev.id returning * into v_rev;
  end if;
  -- every save states the draft's currency, so a draft never leaves it to be guessed
  v_rev := public.customer_order_currency_set(p_workspace_id, v_o, v_rev);
  perform public.customer_order_discount_check(p_workspace_id, v_o.id, v_rev.header);
  -- priced only now: the currency the save sent may not be the one the draft is in, and a price is configured in the
  -- business's currency alone. A new order has no stored lines to compare with.
  v_lines := public.document_lines_priced(p_workspace_id, p_subject, p_lines,
                                          public.document_line_addresses_set(p_workspace_id, p_subject, p_lines, v_lines,
                                                                             v_stored, v_rev.header), v_stored, v_on,
                                          v_rev.header ->> 'currency',
                                          coalesce(p_header ->> 'returns_order_id', v_o.returns_order_id::text), v_o.id,
                                          (v_rev.header ->> 'discount_percent')::numeric, v_discount_was);
  -- the charges come last: until here every step finds a line by its place in what was sent
  v_lines := public.document_charges_set(p_workspace_id, p_subject, p_lines, v_lines, v_stored, v_rev.header, v_on,
                                         v_rev.header ->> 'currency',
                                         case when p_header ? 'order_type' then coalesce(p_header ->> 'order_type', 'sales')
                                              else v_o.order_type end);
  update public.customer_order_revisions set lines = v_lines where id = v_rev.id returning * into v_rev;
  -- the kind is the order's own: its keys are written on the order, never kept in the revision's header
  v_o := public.customer_order_type_set(p_workspace_id, v_o, p_header, v_lines);
  -- the answer says the currency the draft is in: a draft never confirmed takes the business's, whatever was sent,
  -- so the editor shows the currency the server kept
  return jsonb_build_object('order_id', v_o.id, 'revision', v_rev.revision, 'version', v_rev.draft_version,
                            'currency', v_rev.header ->> 'currency',
                            'missing', to_jsonb(public.document_lines_missing(p_workspace_id, v_rev.lines)));
end;
$function$
