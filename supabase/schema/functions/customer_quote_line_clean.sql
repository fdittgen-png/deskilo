-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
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
  v_sells text := nullif(p_line ->> 'sells', '');
  v_unit jsonb := coalesce(nullif(p_line -> 'unit', 'null'::jsonb), '{}'::jsonb);
  v_no_unit boolean;
  v_line_id uuid;
  v_rate uuid;
  v_service uuid;
  v_charge jsonb := nullif(p_line -> 'charge', 'null'::jsonb);
begin
  if p_line is null or jsonb_typeof(p_line) <> 'object' then
    return jsonb_build_object('line', null, 'missing', to_jsonb(array[v_pre || 'shape']));
  end if;
  -- a charge is one unit of a general supply, of no item and no service: one that says no quantity has that one
  if v_charge is not null then
    if v_qty = '' then v_qty := '1'; end if;
    if not public.document_charge_valid(v_charge) then v_missing := v_missing || (v_pre || 'charge'); end if;
    if v_qty ~ v_dec and v_qty::numeric <> 1 then v_missing := v_missing || (v_pre || 'quantity'); end if;
    if v_base ~ v_dec and v_base::numeric > 0 and v_base::numeric <> 1 then v_missing := v_missing || (v_pre || 'base_quantity'); end if;
    if v_supply in ('property', 'goods') then v_missing := v_missing || (v_pre || 'supply'); end if;
    if coalesce(p_line ->> 'item_id', '') <> '' or coalesce(p_line ->> 'variant_id', '') <> '' then
      v_missing := v_missing || (v_pre || 'item');
    end if;
    if coalesce(p_line ->> 'service_id', '') <> '' then v_missing := v_missing || (v_pre || 'service'); end if;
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
  -- what the line sells: a stock item says it by its supply and a catalogue service is a service, whatever was sent
  if v_supply = 'goods' then v_sells := null;
  elsif v_service is not null then v_sells := 'service';
  elsif v_sells not in ('goods', 'service') then v_missing := v_missing || (v_pre || 'sells'); end if;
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
    'service_id', v_service, 'sells', v_sells,
    'item_id', case when v_supply = 'goods' then nullif(p_line ->> 'item_id', '') end,
    'variant_id', case when v_supply = 'goods' then nullif(p_line ->> 'variant_id', '') end,
    -- #4996: the line number as typed or given, kept as text; document_lines_numbered judges it
    'line_no', nullif(btrim(coalesce(p_line ->> 'line_no', '')), ''),
    'requested_on', public.document_day(p_line ->> 'requested_on'),
    'price_source', nullif(p_line ->> 'price_source', ''),
    'policies', public.sales_policies_clean(p_line -> 'policies'),
    -- a charge: its code, whether the server made it, and the group of the lines one charge is split into
    'charge', case when v_charge is not null then jsonb_build_object('code', btrim(v_charge ->> 'code'),
      'auto', coalesce((v_charge ->> 'auto')::boolean, false),
      'group', lower(coalesce(v_charge ->> 'group', gen_random_uuid()::text)), 'with', v_charge ->> 'with') end,
    -- which address the line's goods go to, as a choice alone; document_line_addresses_set copies the address
    'delivery_address', case when jsonb_typeof(p_line -> 'delivery_address') = 'object' then jsonb_build_object(
      'source', p_line #> '{delivery_address,source}', 'address_id', p_line #> '{delivery_address,address_id}') end)));
end
$function$
