-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (three functions are new; the others take the same parameters and answer the same keys and one more, missing. An app of the last
--  release that sends complete lines gets what it gets today, and reads what an unfinished line lacks as empty)
--
-- A draft of a quote or an order may be unfinished.
--
--   * What is left out (the text, the quantity, the price, the unit, the item of a goods line, every line) is stored as absent.
--     What is typed wrong is refused as before, with DKQ06 and the field's name. Nothing is filled in by a guess. An item with
--     variants and none chosen is left out too; where they have prices of their own there is no price until one is chosen.
--   * document_lines_missing names what the stored lines lack, by the names a refusal uses. It is never stored: both saves and
--     every read of a quote and an order answer it as missing.
--   * document_lines_complete refuses an unfinished document. Sending and confirming ask it, since the save no longer does,
--     and so does every conversion of a draft.
--
-- And order_line_price_v1 answers a business that writes invoices only, so the price agreed with a customer stands on an
-- invoice line too.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── what a draft lacks ──────────────────────────────────────────────────────────────────────────────────────────────

-- the goods lines whose item has variants to choose from and none is chosen, each as line_1_variant; an invoice asks it too
create function public.document_lines_variants_open(p_workspace_id uuid, p_lines jsonb)
returns text[] language sql stable set search_path = public as $$
  select coalesce(array_agg('line_' || t.i || '_variant' order by t.i), '{}'::text[])
    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end) with ordinality t(e, i)
   where jsonb_typeof(t.e) = 'object' and t.e ->> 'supply' = 'goods' and nullif(t.e ->> 'variant_id', '') is null
     -- compared as text: the lines of an invoice may still hold an item id that is none
     and exists (select 1 from public.item_variants x
                  where x.workspace_id = p_workspace_id and x.item_id::text = lower(t.e ->> 'item_id') and x.active);
$$;
revoke execute on function public.document_lines_variants_open(uuid, jsonb) from public, anon, authenticated;

-- the parts the stored lines lack, each by its line's place and its name (line_1_unit_price), or lines when there is none
create function public.document_lines_missing(p_workspace_id uuid, p_lines jsonb)
returns text[] language sql stable set search_path = public as $$
  select case when jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) = 0 then array['lines']
    else (select coalesce(array_agg('line_' || t.i || '_' || part.name order by t.i, part.pos), '{}'::text[])
            from jsonb_array_elements(p_lines) with ordinality t(e, i)
           cross join (select public.document_lines_variants_open(p_workspace_id, p_lines) as names) open
           cross join lateral (values
             (1, 'description', t.e ->> 'description' is null),
             (2, 'quantity', t.e ->> 'quantity' is null),
             (3, 'unit_price', t.e ->> 'unit_price' is null),
             (4, 'item', t.e ->> 'supply' = 'goods' and t.e ->> 'item_id' is null),
             (5, 'variant', 'line_' || t.i || '_variant' = any (open.names)),
             (6, 'unit', t.e #>> '{unit,code}' is null)) part(pos, name, absent)
           where part.absent) end;
$$;
revoke execute on function public.document_lines_missing(uuid, jsonb) from public, anon, authenticated;

-- refuses the lines of a document that is not finished, naming every part it lacks
create function public.document_lines_complete(p_workspace_id uuid, p_lines jsonb)
returns void language plpgsql stable set search_path = public as $$
declare
  v_missing constant text[] := public.document_lines_missing(p_workspace_id, p_lines);
begin
  if cardinality(v_missing) > 0 then
    raise exception 'the document is not complete' using errcode = 'DKQ06', detail = array_to_string(v_missing, ',');
  end if;
end;
$$;
revoke execute on function public.document_lines_complete(uuid, jsonb) from public, anon, authenticated;

-- one line as it is stored: its parts checked and written in one way, a part left out kept as absent
-- restates 1271: 19 of 96 lines change
CREATE OR REPLACE FUNCTION public.customer_quote_line_clean(p_line jsonb, p_index integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_missing text[] := '{}';
  v_pre text := 'line_' || p_index || '_';
  v_dec constant text := '^[0-9]{1,12}(\.[0-9]{1,6})?$';
  v_desc text := btrim(coalesce(p_line ->> 'description', ''));
  v_qty text := btrim(coalesce(p_line ->> 'quantity', ''));
  v_price text := btrim(coalesce(p_line ->> 'unit_price', ''));
  v_base text := btrim(coalesce(nullif(p_line ->> 'base_quantity', ''), '1'));
  v_basis text := coalesce(nullif(p_line ->> 'basis', ''), 'net');
  v_supply text := coalesce(p_line ->> 'supply', '');
  v_unit jsonb := coalesce(nullif(p_line -> 'unit', 'null'::jsonb), '{}'::jsonb);
  v_no_unit boolean;
  v_line_id uuid;
  v_rate uuid;
  v_service uuid;
begin
  if p_line is null or jsonb_typeof(p_line) <> 'object' then
    return jsonb_build_object('line', null, 'missing', to_jsonb(array[v_pre || 'shape']));
  end if;
  -- what is left out is no fault here: it is kept as absent, and document_lines_missing names it
  if char_length(v_desc) > 300 then v_missing := v_missing || (v_pre || 'description'); end if;
  if v_qty <> '' and (v_qty !~ v_dec or v_qty::numeric <= 0) then v_missing := v_missing || (v_pre || 'quantity'); end if;
  if v_price <> '' and v_price !~ v_dec then v_missing := v_missing || (v_pre || 'unit_price'); end if;
  if v_base !~ v_dec or v_base::numeric <= 0 then v_missing := v_missing || (v_pre || 'base_quantity'); end if;
  if v_basis not in ('net', 'gross') then v_missing := v_missing || (v_pre || 'basis'); end if;
  if v_supply not in ('general', 'property', 'goods') then v_missing := v_missing || (v_pre || 'supply'); end if;
  -- a goods line may wait for its stock item; what is on hand is read when it is invoiced
  if v_supply = 'goods' and nullif(p_line ->> 'item_id', '') is not null and (p_line ->> 'item_id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
    v_missing := v_missing || (v_pre || 'item');
  end if;
  if v_supply = 'goods' and nullif(p_line ->> 'variant_id', '') is not null
     and (p_line ->> 'variant_id') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
    v_missing := v_missing || (v_pre || 'variant');
  end if;
  -- a unit is whole or left out; half of one is typed wrong
  v_no_unit := jsonb_typeof(v_unit) = 'object' and btrim(coalesce(v_unit ->> 'code', '')) = ''
               and btrim(coalesce(v_unit ->> 'label', '')) = '';
  if not v_no_unit and (btrim(coalesce(v_unit ->> 'code', '')) = '' or char_length(v_unit ->> 'code') > 20
     or btrim(coalesce(v_unit ->> 'label', '')) = '' or char_length(v_unit ->> 'label') > 20
     or (coalesce(v_unit ->> 'un_ece_code', '') <> '' and (v_unit ->> 'un_ece_code') !~ '^[A-Z0-9]{2,3}$')) then
    v_missing := v_missing || (v_pre || 'unit');
  end if;
  if p_line ->> 'line_id' is null then v_line_id := gen_random_uuid();
  elsif (p_line ->> 'line_id') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then v_line_id := (p_line ->> 'line_id')::uuid;
  else v_line_id := null; v_missing := v_missing || (v_pre || 'line_id'); end if;
  if nullif(p_line ->> 'vat_rate_id', '') is null then v_rate := null;
  elsif (p_line ->> 'vat_rate_id') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then v_rate := (p_line ->> 'vat_rate_id')::uuid;
  else v_missing := v_missing || (v_pre || 'vat_rate'); end if;
  -- #4510: a line may name the catalogue service it was picked from (its own, never goods); the business's catalogue is read when the draft is saved
  if nullif(p_line ->> 'service_id', '') is null then v_service := null;
  elsif (p_line ->> 'service_id') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then v_service := (p_line ->> 'service_id')::uuid;
  else v_missing := v_missing || (v_pre || 'service'); end if;
  if v_service is not null and v_supply = 'goods' then v_missing := v_missing || (v_pre || 'service'); end if;
  -- the day the line is wanted by, a calendar day; the document's save judges it against the document's date
  if coalesce(btrim(p_line ->> 'requested_on'), '') <> '' and public.document_day(p_line ->> 'requested_on') is null then
    v_missing := v_missing || (v_pre || 'requested_on');
  end if;
  -- where the price comes from, as the client says it: document_lines_priced takes only the word manual from it
  if coalesce(p_line ->> 'price_source', '') not in
       ('', 'negotiated_price', 'negotiated_discount', 'order_discount', 'promo', 'list', 'manual', 'none') then
    v_missing := v_missing || (v_pre || 'price_source');
  end if;
  if not public.document_address_choice_valid(p_line -> 'delivery_address') then
    v_missing := v_missing || (v_pre || 'delivery_address');
  end if;
  if not public.sales_policies_valid(p_line -> 'policies') then v_missing := v_missing || (v_pre || 'policies'); end if;
  if cardinality(v_missing) > 0 then
    return jsonb_build_object('line', null, 'missing', to_jsonb(v_missing));
  end if;
  return jsonb_build_object('missing', '[]'::jsonb, 'line', jsonb_strip_nulls(jsonb_build_object(
    'line_id', v_line_id, 'description', nullif(v_desc, ''),
    'quantity', trim_scale(nullif(v_qty, '')::numeric)::text,
    'unit_price', trim_scale(nullif(v_price, '')::numeric)::text, 'base_quantity', trim_scale(v_base::numeric)::text,
    'basis', v_basis, 'supply', v_supply,
    'unit', case when not v_no_unit then jsonb_build_object('code', btrim(v_unit ->> 'code'), 'label', btrim(v_unit ->> 'label'),
                               'un_ece_code', coalesce(v_unit ->> 'un_ece_code', '')) end,
    'vat_rate_id', v_rate,
    'service_id', v_service,
    'item_id', case when v_supply = 'goods' then nullif(p_line ->> 'item_id', '') end,
    'variant_id', case when v_supply = 'goods' then nullif(p_line ->> 'variant_id', '') end,
    -- #4996: the line number as typed or given, kept as text; document_lines_numbered judges it
    'line_no', nullif(btrim(coalesce(p_line ->> 'line_no', '')), ''),
    'requested_on', public.document_day(p_line ->> 'requested_on'),
    'price_source', nullif(p_line ->> 'price_source', ''),
    'policies', public.sales_policies_clean(p_line -> 'policies'),
    -- which address the line's goods go to, as a choice alone; document_line_addresses_set copies the address
    'delivery_address', case when jsonb_typeof(p_line -> 'delivery_address') = 'object' then jsonb_build_object(
      'source', p_line #> '{delivery_address,source}', 'address_id', p_line #> '{delivery_address,address_id}') end)));
end
$function$;

-- the lines of a draft as they are stored; none at all is an unfinished draft, not a fault
-- restates 0828
CREATE OR REPLACE FUNCTION public.customer_quote_lines_clean(p_lines jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb := '[]'::jsonb;
  v_missing text[] := '{}';
  v_idx integer := 0;
  v_one jsonb;
  v_ids uuid[] := '{}';
begin
  if p_lines is null or jsonb_typeof(p_lines) <> 'array' then
    raise exception 'a quote needs its lines' using errcode = 'DKQ06', detail = 'lines';
  end if;
  if jsonb_array_length(p_lines) > 100 then v_missing := v_missing || 'lines_too_many'::text; end if;
  if cardinality(v_missing) = 0 then
    for v_one in select e from jsonb_array_elements(p_lines) e loop
      v_idx := v_idx + 1;
      v_one := public.customer_quote_line_clean(v_one, v_idx);
      if jsonb_array_length(v_one -> 'missing') > 0 then
        v_missing := v_missing || array(select jsonb_array_elements_text(v_one -> 'missing'));
      else
        if (v_one #>> '{line,line_id}')::uuid = any (v_ids) then
          v_missing := v_missing || ('line_' || v_idx || '_line_id');
        end if;
        v_ids := v_ids || (v_one #>> '{line,line_id}')::uuid;
        v_out := v_out || jsonb_build_array(v_one -> 'line');
      end if;
    end loop;
  end if;
  if cardinality(v_missing) > 0 then
    raise exception 'the quote is not complete' using errcode = 'DKQ06', detail = array_to_string(v_missing, ',');
  end if;
  return v_out;
end
$function$;

-- ── where the price of an invoice line comes from ───────────────────────────────────────────────────────────────────

-- the price of one line for one customer: agreed, in promotion or from the list, for whoever writes the document
-- restates 1271
CREATE OR REPLACE FUNCTION public.order_line_price_v1(p_workspace_id uuid, p_member_id uuid, p_item_id uuid, p_variant_id uuid, p_unit text, p_quantity numeric, p_on_date date, p_currency text, p_discount_percent numeric DEFAULT NULL::numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- either document's writer may ask; without sales orders the quotes' own switch decides
  if public.feature_effective(p_workspace_id, 'salesOrders') then
    perform public.customer_order_actor(p_workspace_id);
  elsif public.feature_effective(p_workspace_id, 'customerQuotes') is not true
        and public.feature_effective(p_workspace_id, 'standaloneInvoicing') then
    -- a business that writes invoices only: whoever may issue them, by the rule the invoice's own save uses
    if auth.uid() is null then raise exception 'only the issuer of the business prices an invoice line' using errcode = 'DKN01'; end if;
    if public.mcp_is_delegated() then
      raise exception 'invoice lines are priced in the app, not by an assistant' using errcode = 'DKQ07';
    end if;
    perform public.issuing_member(p_workspace_id);
  else
    perform public.customer_quote_actor(p_workspace_id);
  end if;
  if p_member_id is not null and not exists (
       select 1 from public.members m where m.id = p_member_id and m.workspace_id = p_workspace_id) then
    raise exception 'the customer is not of this business' using errcode = 'DKQ06', detail = 'member_id';
  end if;
  if p_discount_percent < 0 or p_discount_percent > 100 or p_discount_percent <> round(p_discount_percent, 2) then
    raise exception 'a discount is a percentage with at most two decimals' using errcode = 'DKQ06', detail = 'discount_percent';
  end if;
  return public.order_line_price(p_workspace_id, p_member_id, p_item_id, p_variant_id, p_unit,
    coalesce(p_on_date, public.workspace_today(p_workspace_id)), p_currency, p_discount_percent);
end
$function$;

-- ── an item with variants and none chosen ───────────────────────────────────────────────────────────────────────────

-- a variant chosen is checked here as before; whether one is still to be chosen is asked in one place alone
-- restates 1023: 2 places change
do $patch$
declare
  v_def text := pg_get_functiondef('public.catalogue_service_lines_missing(uuid,jsonb,jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$    -- #4544: a goods line of an item of this business that has active variants names one of them$o$,
    $n$    -- a variant a goods line names is one of its item's; one left open is named by document_lines_variants_open$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$      if nullif(e ->> 'variant_id', '') is null then
        if exists (select 1 from public.item_variants x
                    where x.item_id = (e ->> 'item_id')::uuid and x.workspace_id = p_workspace_id and x.active) then
          v_out := v_out || ('line_' || v_idx || '_variant');
        end if;
      elsif (e$o$,
    $n$      if (e$n$);
  if v_def is null then
    raise exception '1345: an anchor in catalogue_service_lines_missing is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- an invoice still refuses an item whose variant is not chosen
-- restates 1315: 2 places change
do $patch$
declare
  v_def text := pg_get_functiondef('public.save_standalone_invoice_draft_v1(uuid,uuid,integer,uuid,date,date,text,text,jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, '[]'::jsonb);$o$,
    $n$v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, '[]'::jsonb)
             || public.document_lines_variants_open(p_workspace_id, v_lines);$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, v_draft.lines);$o$,
    $n$v_chk := public.catalogue_service_lines_missing(p_workspace_id, v_lines, v_draft.lines)
             || public.document_lines_variants_open(p_workspace_id, v_lines);$n$);
  if v_def is null then
    raise exception '1345: an anchor in save_standalone_invoice_draft_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── the saves and the reads name what is missing; what goes to a customer is complete ───────────────────────────────

-- restates 1293: one place changes
do $patch$
declare
  v_def text := pg_get_functiondef('public.save_customer_quote_draft_v1(uuid,uuid,integer,uuid,date,date,text,text,text,jsonb,jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$'version', v_rev.draft_version);$o$,
    $n$'version', v_rev.draft_version,
                            'missing', to_jsonb(public.document_lines_missing(p_workspace_id, v_rev.lines)));$n$);
  if v_def is null then
    raise exception '1345: an anchor in save_customer_quote_draft_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- restates 1293: 2 places change
do $patch$
declare
  v_def text := pg_get_functiondef('public.save_customer_order_draft_v1(uuid,uuid,integer,uuid,date,date,text,text,jsonb,jsonb,jsonb,uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$'currency', public.customer_order_revision_currency(v_rev), 'replayed', true);$o$,
    $n$'currency', public.customer_order_revision_currency(v_rev), 'replayed', true,
                                  'missing', to_jsonb(public.document_lines_missing(p_workspace_id, v_rev.lines)));$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$'currency', v_rev.header ->> 'currency');$o$,
    $n$'currency', v_rev.header ->> 'currency',
                            'missing', to_jsonb(public.document_lines_missing(p_workspace_id, v_rev.lines)));$n$);
  if v_def is null then
    raise exception '1345: an anchor in save_customer_order_draft_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- restates 1293: one place changes
do $patch$
declare
  v_def text := pg_get_functiondef('public.customer_quote_json(public.customer_quotes)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$        'totals', case when r.status = 'sent'$o$,
    $n$        -- what a draft still misses, by the names a refusal uses
        'missing', case when r.status = 'draft' then to_jsonb(public.document_lines_missing(r.workspace_id, r.lines)) else '[]'::jsonb end,
        'totals', case when r.status = 'sent'$n$);
  if v_def is null then
    raise exception '1345: an anchor in customer_quote_json is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- restates 1338: one place changes
do $patch$
declare
  v_def text := pg_get_functiondef('public.customer_order_json(public.customer_orders)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$        'totals', case when r.status = 'confirmed'$o$,
    $n$        -- what a draft still misses, by the names a refusal uses
        'missing', case when r.status = 'draft' then to_jsonb(public.document_lines_missing(r.workspace_id, r.lines)) else '[]'::jsonb end,
        'totals', case when r.status = 'confirmed'$n$);
  if v_def is null then
    raise exception '1345: an anchor in customer_order_json is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- restates 1293: one place changes
do $patch$
declare
  v_def text := pg_get_functiondef('public.document_lines_priced(uuid,uuid,jsonb,jsonb,jsonb,date,text,text,uuid,numeric,numeric)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$    if v_item is null then$o$,
    $n$    -- an item is priced by its unit, and by its variant where variants have prices of their own: while either is left
    -- out it has no configured price, and none is guessed
    if v_source <> 'manual' and v_line ->> 'supply' = 'goods' and v_item is not null
       and (v_line -> 'unit' is null
            or (v_line ->> 'variant_id' is null and exists (select 1 from public.item_variants x
                  where x.item_id = v_item and x.workspace_id = p_workspace_id and x.active and x.price_cents is not null))) then
      -- nobody typed the price that was sent, so it is not kept either
      v_line := (v_line - 'unit_price') || jsonb_build_object('price_source', 'none');
    elsif v_item is null then$n$);
  if v_def is null then
    raise exception '1345: an anchor in document_lines_priced is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- sends a draft revision: it is complete, priced as today and frozen
-- restates 0828
CREATE OR REPLACE FUNCTION public.send_customer_quote_v1(p_workspace_id uuid, p_quote_id uuid, p_revision integer, p_expected_version integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_dry jsonb;
  v_frozen jsonb;
begin
  v_actor := public.customer_quote_actor(p_workspace_id);
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
  select * into v_rev from public.customer_quote_revisions r
   where r.quote_id = v_q.id and r.revision = p_revision for update;
  if v_rev.id is null then raise exception 'unknown revision' using errcode = 'DKQ01'; end if;
  if v_rev.status = 'sent' then
    -- sending again answers the same frozen revision, with no second reference
    return jsonb_build_object('quote_id', v_q.id, 'reference', v_q.reference,
                              'revision', v_rev.revision, 'replayed', true);
  end if;
  if v_q.status not in ('draft', 'sent') then
    raise exception 'this quote can no longer be sent' using errcode = 'DKQ03';
  end if;
  if v_rev.draft_version is distinct from p_expected_version then
    raise exception 'the draft changed since it was read' using errcode = 'DKQ02';
  end if;
  if v_rev.valid_until < public.workspace_today(p_workspace_id) then
    raise exception 'the offer is already past its validity' using errcode = 'DKQ04';
  end if;
  perform public.document_lines_complete(p_workspace_id, v_rev.lines);
  perform public.document_prices_current(p_workspace_id, v_q.subject_member_id, v_rev.lines, v_rev.issued_on, null, null, null);
  v_dry := public.customer_quote_dry_run(p_workspace_id, v_actor, v_q.subject_member_id,
                                         v_rev.lines, v_rev.issued_on);
  if jsonb_array_length(v_dry -> 'missing') > 0 then
    raise exception 'the quote is not complete' using errcode = 'DKQ06',
      detail = array_to_string(array(select jsonb_array_elements_text(v_dry -> 'missing')), ',');
  end if;
  if v_q.reference is null then
    update public.customer_quotes
       set reference = public.next_document_number(p_workspace_id, 'quote')
     where id = v_q.id returning * into v_q;
  end if;
  v_frozen := jsonb_build_object(
    'reference', v_q.reference, 'revision', v_rev.revision, 'subject_id', v_q.subject_member_id,
    'issued_on', v_rev.issued_on, 'valid_until', v_rev.valid_until,
    'buyer_reference', v_rev.buyer_reference, 'purchase_order', v_rev.purchase_order, 'notes', v_rev.notes,
    'lines_input', v_rev.lines,
    'header', v_rev.header,
    'lines', v_dry #> '{result,lines}',
    'totals', jsonb_build_object('total_cents', v_dry #> '{result,total_cents}',
                                 'currency', v_dry #> '{result,currency}',
                                 'vat_totals', v_dry #> '{result,vat_totals}'));
  update public.customer_quote_revisions r
     set superseded_at = now()
   where r.quote_id = v_q.id and r.status = 'sent' and r.superseded_at is null;
  update public.customer_quote_revisions set
    status = 'sent', frozen = v_frozen, sent_at = now(), sent_by_member_id = v_actor.id,
    content_digest = encode(sha256(convert_to(v_frozen::text, 'UTF8')), 'hex')
   where id = v_rev.id returning * into v_rev;
  update public.customer_quotes set status = 'sent' where id = v_q.id;
  return jsonb_build_object('quote_id', v_q.id, 'reference', v_q.reference,
                            'revision', v_rev.revision, 'digest', v_rev.content_digest, 'replayed', false);
end
$function$;

-- restates 1291: one place changes
do $patch$
declare
  v_def text := pg_get_functiondef('public.confirm_customer_order_v1(uuid,uuid,integer,integer)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_o.order_type = 'return' then$o$,
    $n$  perform public.document_lines_complete(p_workspace_id, v_rev.lines);
  if v_o.order_type = 'return' then$n$);
  if v_def is null then
    raise exception '1345: an anchor in confirm_customer_order_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- restates 1291: one place changes
do $patch$
declare
  v_def text := pg_get_functiondef('public.create_order_from_quote_v1(uuid,uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_q.status <> 'accepted' then$o$,
    $n$  if v_q.status = 'draft' then
    perform public.document_lines_complete(p_workspace_id, (select r.lines from public.customer_quote_revisions r
                                             where r.quote_id = v_q.id and r.status = 'draft'));
  end if;
  if v_q.status <> 'accepted' then$n$);
  if v_def is null then
    raise exception '1345: an anchor in create_order_from_quote_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- the invoice draft of an accepted quote; an unfinished draft is refused by the names of what it lacks
-- restates 0828
CREATE OR REPLACE FUNCTION public.prepare_quote_conversion_v1(p_workspace_id uuid, p_quote_id uuid, p_service_date date, p_due_on date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_q public.customer_quotes;
  v_rev public.customer_quote_revisions;
  v_draft public.standalone_invoice_drafts;
  v_preview jsonb;
begin
  perform public.customer_quote_actor(p_workspace_id);
  select * into v_q from public.customer_quotes
   where id = p_quote_id and workspace_id = p_workspace_id for update;
  if v_q.id is null then raise exception 'unknown quote' using errcode = 'DKQ01'; end if;
  if exists (select 1 from public.customer_quote_conversions c where c.quote_id = v_q.id) then
    raise exception 'this quote was already converted' using errcode = 'DKQ03';
  end if;
  if v_q.status = 'draft' then
    perform public.document_lines_complete(p_workspace_id, (select r.lines from public.customer_quote_revisions r
                                             where r.quote_id = v_q.id and r.status = 'draft'));
  end if;
  if v_q.status <> 'accepted' then
    raise exception 'only an accepted quote is converted' using errcode = 'DKQ03';
  end if;
  -- #4623: a quote with an order that stands is invoiced from its order
  if exists (select 1 from public.customer_orders o
              where o.origin_quote_id = v_q.id and o.status <> 'cancelled') then
    raise exception 'this quote has an order: invoice the order' using errcode = 'DKQ03';
  end if;
  select r.* into v_rev from public.customer_quote_decisions d
    join public.customer_quote_revisions r on r.id = d.revision_id where d.quote_id = v_q.id;
  select * into v_draft from public.standalone_invoice_drafts d
   where d.origin_quote_id = v_q.id and d.workspace_id = p_workspace_id for update;
  if v_draft.id is not null and v_draft.status = 'issued' then
    raise exception 'the invoice of this quote was already issued' using errcode = 'DKQ03';
  end if;
  if v_draft.id is not null
     and (v_draft.subject_member_id is distinct from v_q.subject_member_id
          or v_draft.lines is distinct from v_rev.lines) then
    raise exception 'the invoice draft no longer matches the accepted quote' using errcode = 'DKQ02';
  end if;
  if v_draft.id is null then
    insert into public.standalone_invoice_drafts
      (workspace_id, subject_member_id, service_date, due_on, buyer_reference, purchase_order, lines, origin_quote_id, payment_term_profile_id)
    values (p_workspace_id, v_q.subject_member_id, p_service_date, p_due_on,
            v_rev.buyer_reference, v_rev.purchase_order, v_rev.lines, v_q.id, v_rev.payment_term_profile_id)
    returning * into v_draft;
  else
    perform set_config('deskilo.quote_conversion', v_draft.id::text, true);
    update public.standalone_invoice_drafts
       set service_date = p_service_date, due_on = p_due_on, revision = revision + 1,
           payment_term_profile_id = v_rev.payment_term_profile_id
     where id = v_draft.id returning * into v_draft;
    perform set_config('deskilo.quote_conversion', '', true);
  end if;
  -- the preview runs the real issuer in a block it rolls back: the guard lets it by
  perform set_config('deskilo.quote_conversion', v_draft.id::text, true);
  v_preview := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);
  perform set_config('deskilo.quote_conversion', '', true);
  return jsonb_build_object(
    'draft_id', v_draft.id, 'draft_revision', v_draft.revision, 'quote_revision', v_rev.revision,
    'preview', v_preview,
    -- the authoritative difference between what was accepted and what would be issued now
    'accepted_total_cents', v_rev.frozen #>> '{totals,total_cents}',
    'context_changed', (v_preview #>> '{preview,total_cents}') is distinct from (v_rev.frozen #>> '{totals,total_cents}')
                       or (v_preview #> '{preview,vat_totals}') is distinct from (v_rev.frozen #> '{totals,vat_totals}'),
    'review_digest', encode(sha256(convert_to(coalesce((v_preview -> 'preview')::text, ''), 'UTF8')), 'hex'));
end
$function$;

-- restates 1120: one place changes
do $patch$
declare
  v_def text := pg_get_functiondef('public.convert_customer_quote_v1(uuid,uuid,integer,uuid,text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_q.status <> 'accepted' then$o$,
    $n$  if v_q.status = 'draft' then
    perform public.document_lines_complete(p_workspace_id, (select r.lines from public.customer_quote_revisions r
                                             where r.quote_id = v_q.id and r.status = 'draft'));
  end if;
  if v_q.status <> 'accepted' then$n$);
  if v_def is null then
    raise exception '1345: an anchor in convert_customer_quote_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- the invoice draft of a confirmed order; an unfinished draft order is refused by the names of what it lacks
-- restates 1122
CREATE OR REPLACE FUNCTION public.prepare_order_invoice_v1(p_workspace_id uuid, p_order_id uuid, p_service_date date, p_due_on date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_o public.customer_orders;
  v_rev public.customer_order_revisions;
  v_draft public.standalone_invoice_drafts;
  v_preview jsonb;
begin
  perform public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  -- a return order is a document only: it is never invoiced
  if v_o.order_type = 'return' then
    raise exception 'a return order is not invoiced' using errcode = 'DKQ11';
  end if;
  if exists (select 1 from public.customer_order_invoicings i where i.order_id = v_o.id) then
    raise exception 'this order was already invoiced' using errcode = 'DKQ03';
  end if;
  if v_o.status = 'draft' then
    perform public.document_lines_complete(p_workspace_id, (select r.lines from public.customer_order_revisions r
                                             where r.order_id = v_o.id and r.status = 'draft'));
  end if;
  if v_o.status <> 'confirmed' then
    raise exception 'only a confirmed order is invoiced' using errcode = 'DKQ03';
  end if;
  v_rev := public.customer_order_in_force(v_o.id);
  select * into v_draft from public.standalone_invoice_drafts d
   where d.origin_order_id = v_o.id and d.workspace_id = p_workspace_id for update;
  if v_draft.id is not null
     and (v_draft.subject_member_id is distinct from v_o.subject_member_id or v_draft.lines is distinct from v_rev.lines) then
    -- an amendment confirmed since the last preview: the draft follows the revision in force
    perform set_config('deskilo.order_invoicing', v_draft.id::text, true);
    update public.standalone_invoice_drafts
       set lines = v_rev.lines, purchase_order = v_rev.buyer_reference
     where id = v_draft.id returning * into v_draft;
    perform set_config('deskilo.order_invoicing', '', true);
  end if;
  if v_draft.id is null then
    insert into public.standalone_invoice_drafts
      (workspace_id, subject_member_id, service_date, due_on, purchase_order, lines, origin_order_id,
       payment_term_profile_id, payment_method)
    values (p_workspace_id, v_o.subject_member_id, p_service_date, p_due_on, v_rev.buyer_reference, v_rev.lines, v_o.id,
            v_rev.payment_term_profile_id, v_rev.header ->> 'payment_method')
    returning * into v_draft;
  else
    perform set_config('deskilo.order_invoicing', v_draft.id::text, true);
    update public.standalone_invoice_drafts
       set service_date = p_service_date, due_on = p_due_on, revision = revision + 1,
           payment_term_profile_id = v_rev.payment_term_profile_id, payment_method = v_rev.header ->> 'payment_method'
     where id = v_draft.id returning * into v_draft;
    perform set_config('deskilo.order_invoicing', '', true);
  end if;
  -- the preview runs the real issuer in a block it rolls back: the guard lets it by
  perform set_config('deskilo.order_invoicing', v_draft.id::text, true);
  v_preview := public.preview_standalone_invoice_v1(p_workspace_id, v_draft.id, v_draft.revision);
  perform set_config('deskilo.order_invoicing', '', true);
  return jsonb_build_object(
    'draft_id', v_draft.id, 'draft_revision', v_draft.revision, 'order_revision', v_rev.revision,
    'preview', v_preview,
    -- the authoritative difference between what the order froze and what would be issued now
    'accepted_total_cents', v_rev.frozen #>> '{totals,total_cents}',
    'context_changed', (v_preview #>> '{preview,total_cents}') is distinct from (v_rev.frozen #>> '{totals,total_cents}')
                       or (v_preview #> '{preview,vat_totals}') is distinct from (v_rev.frozen #> '{totals,vat_totals}'),
    'review_digest', encode(sha256(convert_to(coalesce((v_preview -> 'preview')::text, ''), 'UTF8')), 'hex'));
end
$function$;

-- restates 1242: one place changes
do $patch$
declare
  v_def text := pg_get_functiondef('public.invoice_customer_order_v1(uuid,uuid,integer,uuid,text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_o.status <> 'confirmed' then$o$,
    $n$  if v_o.status = 'draft' then
    perform public.document_lines_complete(p_workspace_id, (select r.lines from public.customer_order_revisions r
                                             where r.order_id = v_o.id and r.status = 'draft'));
  end if;
  if v_o.status <> 'confirmed' then$n$);
  if v_def is null then
    raise exception '1345: an anchor in invoice_customer_order_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── who may call them: as before ────────────────────────────────────────────────────────────────────────────────────
revoke execute on function public.customer_quote_line_clean(jsonb, integer) from public, anon;
revoke execute on function public.customer_quote_lines_clean(jsonb) from public, anon;
revoke execute on function public.order_line_price_v1(uuid, uuid, uuid, uuid, text, numeric, date, text, numeric) from public, anon;
revoke execute on function public.send_customer_quote_v1(uuid, uuid, integer, integer) from public, anon;
revoke execute on function public.prepare_quote_conversion_v1(uuid, uuid, date, date) from public, anon;
revoke execute on function public.prepare_order_invoice_v1(uuid, uuid, date, date) from public, anon;

select public.set_deskilo_schema_version(1345);
