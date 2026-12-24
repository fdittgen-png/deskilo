-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two functions are new; the others take the same parameters and answer the same keys and one more, missing. An app of the last
--  release that sends complete lines gets what it gets today, and reads what an unfinished line lacks as empty)
--
-- A draft of a quote or an order may be unfinished.
--
--   * What is left out (the text, the quantity, the price, the unit, the item of a goods line, every line) is stored as absent.
--     What is typed wrong is refused as before, with DKQ06 and the field's name. Nothing is filled in by a guess.
--   * document_lines_missing names what the stored lines lack, by the names a refusal uses. It is never stored: both saves and
--     every read of a quote and an order answer it as missing.
--   * document_lines_complete refuses an unfinished document. Sending and confirming ask it, since the save no longer does,
--     and so does every conversion of a draft.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── what a draft lacks ──────────────────────────────────────────────────────────────────────────────────────────────

-- the parts the stored lines lack, each by its line's place and its name (line_1_unit_price), or lines when there is none
create function public.document_lines_missing(p_lines jsonb)
returns text[] language sql immutable set search_path = public as $$
  select case when jsonb_typeof(p_lines) is distinct from 'array' or jsonb_array_length(p_lines) = 0 then array['lines']
    else (select coalesce(array_agg('line_' || t.i || '_' || part.name order by t.i, part.pos), '{}'::text[])
            from jsonb_array_elements(p_lines) with ordinality t(e, i)
           cross join lateral (values
             (1, 'description', t.e ->> 'description' is null),
             (2, 'quantity', t.e ->> 'quantity' is null),
             (3, 'unit_price', t.e ->> 'unit_price' is null),
             (4, 'item', t.e ->> 'supply' = 'goods' and t.e ->> 'item_id' is null),
             (5, 'unit', t.e #>> '{unit,code}' is null)) part(pos, name, absent)
           where part.absent) end;
$$;
revoke execute on function public.document_lines_missing(jsonb) from public, anon, authenticated;

-- refuses the lines of a document that is not finished, naming every part it lacks
create function public.document_lines_complete(p_lines jsonb)
returns void language plpgsql immutable set search_path = public as $$
declare
  v_missing constant text[] := public.document_lines_missing(p_lines);
begin
  if cardinality(v_missing) > 0 then
    raise exception 'the document is not complete' using errcode = 'DKQ06', detail = array_to_string(v_missing, ',');
  end if;
end;
$$;
revoke execute on function public.document_lines_complete(jsonb) from public, anon, authenticated;

-- one line as it is stored: its parts checked and written in one way, a part left out kept as absent
-- restates 1271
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

-- ── the saves and the reads name what is missing; what goes to a customer is complete ───────────────────────────────

-- restates 1293: one place changes
do $patch$
declare
  v_def text := pg_get_functiondef('public.save_customer_quote_draft_v1(uuid,uuid,integer,uuid,date,date,text,text,text,jsonb,jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$'version', v_rev.draft_version);$o$,
    $n$'version', v_rev.draft_version,
                            'missing', to_jsonb(public.document_lines_missing(v_rev.lines)));$n$);
  if v_def is null then
    raise exception '1344: an anchor in save_customer_quote_draft_v1 is not found exactly once' using errcode = 'P0001';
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
                                  'missing', to_jsonb(public.document_lines_missing(v_rev.lines)));$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$'currency', v_rev.header ->> 'currency');$o$,
    $n$'currency', v_rev.header ->> 'currency',
                            'missing', to_jsonb(public.document_lines_missing(v_rev.lines)));$n$);
  if v_def is null then
    raise exception '1344: an anchor in save_customer_order_draft_v1 is not found exactly once' using errcode = 'P0001';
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
        'missing', case when r.status = 'draft' then to_jsonb(public.document_lines_missing(r.lines)) else '[]'::jsonb end,
        'totals', case when r.status = 'sent'$n$);
  if v_def is null then
    raise exception '1344: an anchor in customer_quote_json is not found exactly once' using errcode = 'P0001';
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
        'missing', case when r.status = 'draft' then to_jsonb(public.document_lines_missing(r.lines)) else '[]'::jsonb end,
        'totals', case when r.status = 'confirmed'$n$);
  if v_def is null then
    raise exception '1344: an anchor in customer_order_json is not found exactly once' using errcode = 'P0001';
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
    $n$    -- an item is priced by its unit: while the unit is left out it has no configured price, and none is guessed
    if v_item is null or (v_source <> 'manual' and v_line ->> 'supply' = 'goods' and v_line -> 'unit' is null) then$n$);
  if v_def is null then
    raise exception '1344: an anchor in document_lines_priced is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- restates 1266: one place changes
do $patch$
declare
  v_def text := pg_get_functiondef('public.send_customer_quote_v1(uuid,uuid,integer,integer)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  perform public.document_prices_current($o$,
    $n$  perform public.document_lines_complete(v_rev.lines);
  perform public.document_prices_current($n$);
  if v_def is null then
    raise exception '1344: an anchor in send_customer_quote_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- restates 1291: one place changes
do $patch$
declare
  v_def text := pg_get_functiondef('public.confirm_customer_order_v1(uuid,uuid,integer,integer)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_o.order_type = 'return' then$o$,
    $n$  perform public.document_lines_complete(v_rev.lines);
  if v_o.order_type = 'return' then$n$);
  if v_def is null then
    raise exception '1344: an anchor in confirm_customer_order_v1 is not found exactly once' using errcode = 'P0001';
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
    perform public.document_lines_complete((select r.lines from public.customer_quote_revisions r
                                             where r.quote_id = v_q.id and r.status = 'draft'));
  end if;
  if v_q.status <> 'accepted' then$n$);
  if v_def is null then
    raise exception '1344: an anchor in create_order_from_quote_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- restates 1120: one place changes
do $patch$
declare
  v_def text := pg_get_functiondef('public.prepare_quote_conversion_v1(uuid,uuid,date,date)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_q.status <> 'accepted' then$o$,
    $n$  if v_q.status = 'draft' then
    perform public.document_lines_complete((select r.lines from public.customer_quote_revisions r
                                             where r.quote_id = v_q.id and r.status = 'draft'));
  end if;
  if v_q.status <> 'accepted' then$n$);
  if v_def is null then
    raise exception '1344: an anchor in prepare_quote_conversion_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- restates 1120: one place changes
do $patch$
declare
  v_def text := pg_get_functiondef('public.convert_customer_quote_v1(uuid,uuid,integer,uuid,text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_q.status <> 'accepted' then$o$,
    $n$  if v_q.status = 'draft' then
    perform public.document_lines_complete((select r.lines from public.customer_quote_revisions r
                                             where r.quote_id = v_q.id and r.status = 'draft'));
  end if;
  if v_q.status <> 'accepted' then$n$);
  if v_def is null then
    raise exception '1344: an anchor in convert_customer_quote_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- restates 1289: one place changes
do $patch$
declare
  v_def text := pg_get_functiondef('public.prepare_order_invoice_v1(uuid,uuid,date,date)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_o.status <> 'confirmed' then$o$,
    $n$  if v_o.status = 'draft' then
    perform public.document_lines_complete((select r.lines from public.customer_order_revisions r
                                             where r.order_id = v_o.id and r.status = 'draft'));
  end if;
  if v_o.status <> 'confirmed' then$n$);
  if v_def is null then
    raise exception '1344: an anchor in prepare_order_invoice_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- restates 1242: one place changes
do $patch$
declare
  v_def text := pg_get_functiondef('public.invoice_customer_order_v1(uuid,uuid,integer,uuid,text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_o.status <> 'confirmed' then$o$,
    $n$  if v_o.status = 'draft' then
    perform public.document_lines_complete((select r.lines from public.customer_order_revisions r
                                             where r.order_id = v_o.id and r.status = 'draft'));
  end if;
  if v_o.status <> 'confirmed' then$n$);
  if v_def is null then
    raise exception '1344: an anchor in invoice_customer_order_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1344);
