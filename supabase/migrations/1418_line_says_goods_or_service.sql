-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
--
-- A line of an invoice says whether it sells goods or a service, under a key of its own: "sells" with the words goods and
-- service. Without the key nobody said it. It is not "supply": that word decides the VAT, the place of supply and the day the
-- tax falls due, and none of them reads "sells".
--   * The month's invoice says it for a charge from the catalogue, by what the service is when the invoice is made, and for a
--     charge that is a service by what it is: a rental, a package, a guest pass.
--   * A line of a catalogue service or of a rental says service, whatever was sent. A line typed freely keeps the answer it was
--     sent, and any other word is refused as a missing part of that line. A line without an answer is saved, sent and issued.
--   * A quote and an order keep the answer, so the order, the invoice and the credit note made from them have it as well.
-- No issued invoice changes. An app of an earlier release sends no answer and works as before.

-- The definition p_def with the one place that matches p_pattern written as p_new; null unless there is exactly one.
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

-- The month's invoice. A charge without an event that has its own day comes from no catalogue: a rental or a guest pass.
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.invoice_lines_for(uuid, text)'::regprocedure),
    $p$vat_percent,\s*supply_class\s+from\s+public\.ledger_entries\s+le\M$p$,
    $n$vat_percent, supply_class,
           -- what the charge sells: by the service it names, as that service is now; null where nothing says it
           case when le.kind <> 'charge' then null
                when le.category = 'package' then 'service'
                when le.category = 'service' and le.event_id is null and le.occurred_on is not null then 'service'
                when le.category = 'service' then
                  (select case when s.stockable then 'goods' else 'service' end
                     from public.events e
                     join public.services s on s.id::text = e.payload ->> 'service_id' and s.workspace_id = e.workspace_id
                    where e.id = le.event_id)
           end as sells
      from public.ledger_entries le$n$);
  v_def := pg_temp.place_replace(v_def,
    $p$else\s+jsonb_build_object\('reservation_charge_id',\s*v_row\.rental_charge\)\s+end\s*\);$p$,
    $n$else jsonb_build_object('reservation_charge_id', v_row.rental_charge) end
      || case when v_row.sells is null then '{}'::jsonb else jsonb_build_object('sells', v_row.sells) end);$n$);
  if v_def is null then
    raise exception '1418: the invoice_lines_for place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- A line of a single invoice, a quote's or an order's invoice, a class and a receipt.
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(
    pg_get_functiondef('public.standalone_invoice_line_v1(jsonb, integer, text, numeric, text, date)'::regprocedure),
    $p$v_supply\s+text\s*:=\s*coalesce\(p_line\s*->>\s*'supply',\s*''\);$p$,
    $n$\&
  v_sells text := nullif(p_line ->> 'sells', '');$n$);
  v_def := pg_temp.place_replace(v_def,
    $p$if\s+v_supply\s+not\s+in\s*\('general',\s*'property'\)\s+then[^;]*;\s*end\s+if\s*;$p$,
    $n$\&
  -- a catalogue service and a rental are services, whatever was sent; no VAT rule reads this answer
  if nullif(p_line ->> 'service_id', '') is not null or nullif(p_line ->> 'reservation_charge_id', '') is not null then
    v_sells := 'service';
  elsif v_sells not in ('goods', 'service') then
    v_missing := v_missing || (v_pre || 'sells');
  end if;$n$);
  v_def := pg_temp.place_replace(v_def,
    $p$return\s+v_ret\s*;\s*end\M$p$,
    $n$if v_sells is not null then
    v_ret := jsonb_set(v_ret, '{line,commercial,sells}', to_jsonb(v_sells));
  end if;
  return v_ret;
end$n$);
  if v_def is null then
    raise exception '1418: the standalone_invoice_line_v1 place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- A single invoice as it is saved: a stock item is goods by its supply, so an answer sent with it is dropped. Written whole
-- from its snapshot, which carries the two earlier patches.
-- restates 0996: 2 of 77 lines change
CREATE OR REPLACE FUNCTION public.save_standalone_invoice_draft_v1(p_workspace_id uuid, p_draft_id uuid, p_expected_revision integer, p_subject uuid, p_service_date date, p_due_on date, p_buyer_reference text, p_purchase_order text, p_lines jsonb)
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
begin
  v_actor := public.issuing_member(p_workspace_id);

  if not public.feature_effective(p_workspace_id, 'standaloneInvoicing') then
    raise exception 'invoice_essentials_missing'
      using errcode = 'DKI01', detail = 'invoice_feature_disabled';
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
end $function$;
revoke execute on function public.save_standalone_invoice_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb) from public, anon;
grant execute on function public.save_standalone_invoice_draft_v1(uuid, uuid, integer, uuid, date, date, text, text, jsonb) to authenticated;

-- A line of a quote or an order, as it is stored.
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(pg_get_functiondef('public.customer_quote_line_clean(jsonb, integer)'::regprocedure),
    $p$v_supply\s+text\s*:=\s*coalesce\(p_line\s*->>\s*'supply',\s*''\);$p$,
    $n$\&
  v_sells text := nullif(p_line ->> 'sells', '');$n$);
  v_def := pg_temp.place_replace(v_def,
    $p$if\s+v_service\s+is\s+not\s+null\s+and\s+v_supply\s*=\s*'goods'\s+then[^;]*;\s*end\s+if\s*;$p$,
    $n$\&
  -- what the line sells: a stock item says it by its supply and a catalogue service is a service, whatever was sent
  if v_supply = 'goods' then v_sells := null;
  elsif v_service is not null then v_sells := 'service';
  elsif v_sells not in ('goods', 'service') then v_missing := v_missing || (v_pre || 'sells'); end if;$n$);
  v_def := pg_temp.place_replace(v_def, $p$'service_id',\s*v_service,$p$, $n$'service_id', v_service, 'sells', v_sells,$n$);
  if v_def is null then
    raise exception '1418: the customer_quote_line_clean place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- A line of the till: an item of the catalogue that is no stock item is a service.
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(
    pg_get_functiondef('public.counter_lines_of(uuid, jsonb, text, text, date)'::regprocedure),
    $p$if\s+coalesce\(v_in\s*->>\s*'description',\s*''\)\s*=\s*''\s+then$p$,
    $n$v_in := (v_in - 'sells') || case when v_item.stockable then '{}'::jsonb else '{"sells": "service"}'::jsonb end;
      if coalesce(v_in ->> 'description', '') = '' then$n$);
  if v_def is null then
    raise exception '1418: the counter_lines_of place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- What the server writes itself without naming a service: hours of a project, a subscription to classes and a pass for them.
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(
    (select pg_get_functiondef(p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'project_invoice_entries'),
    $p$else\s+'goods'\s+end,\s*'item_id',\s*e\.item,$p$,
    $n$else 'goods' end,'sells',case when e.kind='Time' then 'service' end,'item_id',e.item,$n$);
  if v_def is null then
    raise exception '1418: the project_invoice_entries place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  v_def := pg_temp.place_replace(
    pg_get_functiondef('public.session_subscription_bill(public.session_subscriptions, text)'::regprocedure),
    $p$'supply',\s*'general',$p$, $n$'supply', 'general', 'sells', 'service',$n$);
  if v_def is null then
    raise exception '1418: the session_subscription_bill place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  v_def := pg_temp.place_replace(
    pg_get_functiondef('public.session_entitlement_sell_core(uuid, uuid, uuid, uuid, text, public.members)'::regprocedure),
    $p$'supply',\s*'general',$p$, $n$'supply', 'general', 'sells', 'service',$n$);
  if v_def is null then
    raise exception '1418: the session_entitlement_sell_core place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- A deposit kept or paid double when a class is cancelled is a compensation and sells nothing, so it does not take over what
-- the line of the deposit said.
do $patch$
declare
  v_def text;
  v_name text;
begin
  foreach v_name in array array['session_deposit_compensation_issue', 'session_deposit_indemnity_issue'] loop
    v_def := pg_temp.place_replace(
      (select pg_get_functiondef(p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = v_name),
      $p$'commercial',\s*\(v_line\s*->\s*'commercial'\)\s*\|\|$p$,
      $n$'commercial', ((v_line -> 'commercial') - 'sells') ||$n$);
    if v_def is null then
      raise exception '1418: the % place is not found exactly once', v_name using errcode = 'P0001';
    end if;
    execute v_def;
  end loop;
end
$patch$;

-- The deposit of a quote says what its part sells where a line of that part was answered and all its lines agree. The parts,
-- their amounts and what the deposit is asked "for" stay as they are.
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.place_replace(
    (select pg_get_functiondef(p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'quote_deposit_split'),
    $p$'property'\s+as\s+property,$p$,
    $n$'property' as property,
           x.l #> '{commercial,sells}' is not null as answered,
           case x.l #>> '{commercial,supply}' when 'goods' then 'goods' when 'property' then 'service'
                else x.l #>> '{commercial,sells}' end as sells,$n$);
  v_def := pg_temp.place_replace(v_def, $p$bool_and\(property\)\s+as\s+property,$p$,
    $n$\&
           case when bool_or(answered) and count(sells) = count(*) and min(sells) = max(sells) then min(sells) end as sells,$n$);
  v_def := pg_temp.place_replace(v_def, $p$'for',\s*kind,$p$, $n$'for', kind, 'sells', sells,$n$);
  if v_def is null then
    raise exception '1418: the quote_deposit_split place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  v_def := pg_temp.place_replace(
    (select pg_get_functiondef(p.oid) from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'quote_deposit_draft_lines'),
    $p$'supply',\s*s\.p\s*->>\s*'supply',$p$, $n$'supply', s.p ->> 'supply', 'sells', s.p ->> 'sells',$n$);
  if v_def is null then
    raise exception '1418: the quote_deposit_draft_lines place is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1418);
