-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.standalone_invoice_line_v1(p_line jsonb, p_index integer, p_currency text, p_percent numeric, p_category text, p_tax_point date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_missing text[] := '{}';
  v_pre text := 'line_' || p_index || '_';
  v_qty_text text := btrim(coalesce(p_line ->> 'quantity', ''));
  v_price_text text := btrim(coalesce(p_line ->> 'unit_price', ''));
  v_base_text text := btrim(coalesce(nullif(p_line ->> 'base_quantity', ''), '1'));
  v_basis text := coalesce(p_line ->> 'basis', '');
  v_supply text := coalesce(p_line ->> 'supply', '');
  v_sells text := nullif(p_line ->> 'sells', '');
  v_desc text := btrim(coalesce(p_line ->> 'description', ''));
  v_unit jsonb := coalesce(p_line -> 'unit', '{}'::jsonb);
  v_unit_code text; v_unit_label text; v_unit_un text;
  v_qty numeric; v_price numeric; v_base numeric;
  v_exp integer := public.currency_minor_digits(p_currency);
  v_raw numeric; v_amount bigint; v_net bigint; v_tax bigint; v_gross bigint; v_t bigint;
  v_pct numeric := coalesce(p_percent, 0);
  v_line_id uuid;
  v_dec constant text := '^[0-9]{1,12}(\.[0-9]{1,6})?$';
  v_ret jsonb;
begin
  if v_desc = '' or char_length(v_desc) > 300 then v_missing := v_missing || (v_pre || 'description'); end if;
  if v_qty_text !~ v_dec then v_missing := v_missing || (v_pre || 'quantity');
  else
    v_qty := v_qty_text::numeric;
    if v_qty <= 0 then v_missing := v_missing || (v_pre || 'quantity'); end if;
  end if;
  if v_price_text !~ v_dec then v_missing := v_missing || (v_pre || 'unit_price');
  else v_price := v_price_text::numeric; end if;
  if v_base_text !~ v_dec then v_missing := v_missing || (v_pre || 'base_quantity');
  else
    v_base := v_base_text::numeric;
    if v_base <= 0 then v_missing := v_missing || (v_pre || 'base_quantity'); end if;
  end if;
  if v_basis not in ('net', 'gross') then v_missing := v_missing || (v_pre || 'basis'); end if;
  -- goods and every kind this version does not interpret are refused, never
  -- read as a service
  if v_supply not in ('general', 'property') then v_missing := v_missing || (v_pre || 'supply'); end if;
  -- a catalogue service and a rental are services, whatever was sent; no VAT rule reads this answer
  if nullif(p_line ->> 'service_id', '') is not null or nullif(p_line ->> 'reservation_charge_id', '') is not null then
    v_sells := 'service';
  elsif v_sells not in ('goods', 'service') then
    v_missing := v_missing || (v_pre || 'sells');
  end if;
  v_unit_code := btrim(coalesce(v_unit ->> 'code', ''));
  v_unit_label := btrim(coalesce(v_unit ->> 'label', ''));
  v_unit_un := btrim(coalesce(v_unit ->> 'un_ece_code', ''));
  if v_unit_code = '' or char_length(v_unit_code) > 20 or v_unit_label = '' or char_length(v_unit_label) > 20
     or (v_unit_un <> '' and v_unit_un !~ '^[A-Z0-9]{2,3}$') then
    v_missing := v_missing || (v_pre || 'unit');
  end if;
  v_line_id := case when (p_line ->> 'line_id') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then (p_line ->> 'line_id')::uuid end;
  if v_line_id is null then v_missing := v_missing || (v_pre || 'line_id'); end if;
  if cardinality(v_missing) > 0 then
    return jsonb_build_object('line', null, 'missing', to_jsonb(v_missing));
  end if;

  v_raw := v_qty * v_price / v_base * (10::numeric ^ v_exp);
  if v_raw > 2000000000 then
    return jsonb_build_object('line', null, 'missing', to_jsonb(array[v_pre || 'amount']));
  end if;
  v_amount := round(v_raw)::bigint;   -- half away from zero
  if v_basis = 'gross' then
    v_gross := v_amount;
    v_net := round(v_gross * 100.0 / (100 + v_pct))::bigint;
    v_tax := v_gross - v_net;
  else
    v_net := v_amount;
    v_tax := null;
    -- the tax that keeps the legacy reader's split of the gross equal to this net
    foreach v_t in array array[round(v_net * v_pct / 100)::bigint,
                               round(v_net * v_pct / 100)::bigint - 1,
                               round(v_net * v_pct / 100)::bigint + 1] loop
      if v_t >= 0 and round((v_net + v_t) * 100.0 / (100 + v_pct))::bigint = v_net then
        v_tax := v_t; exit;
      end if;
    end loop;
    if v_tax is null then
      return jsonb_build_object('line', null, 'missing', to_jsonb(array[v_pre || 'amount']));
    end if;
    v_gross := v_net + v_tax;
  end if;
  if v_gross > 2000000000 then
    return jsonb_build_object('line', null, 'missing', to_jsonb(array[v_pre || 'amount']));
  end if;
  v_ret := jsonb_build_object('missing', '[]'::jsonb, 'line', jsonb_build_object(
    'kind', 'service',
    'label', v_desc,
    'quantity', 1,
    'amount_cents', v_gross,
    'vat_percent', v_pct,
    'vat_category', p_category,
    'supply', v_supply,
    'commercial', jsonb_build_object(
      'version', 1,
      'line_id', v_line_id,
      'quantity', trim_scale(v_qty)::text,
      'unit', jsonb_build_object('code', v_unit_code, 'un_ece_code', v_unit_un, 'label', v_unit_label),
      'unit_price', jsonb_build_object(
        'amount', trim_scale(v_price)::text, 'currency', upper(p_currency),
        'basis', v_basis, 'base_quantity', trim_scale(v_base)::text),
      'supply', v_supply,
      'tax_facts', jsonb_build_object('tax_point', p_tax_point::text, 'category', p_category,
                                       'vat_percent', v_pct),
      'amounts', jsonb_build_object(
        'currency', upper(p_currency), 'net_minor', v_net::text,
        'tax_minor', v_tax::text, 'gross_minor', v_gross::text,
        'rule', 'half_up_per_line'))));
  -- #4510: the line keeps the identity of the catalogue service it was picked from, with what was agreed
  if nullif(p_line ->> 'service_id', '') is not null then
    v_ret := jsonb_set(v_ret, '{line,commercial,service_id}', to_jsonb(p_line ->> 'service_id'));
  end if;
  if v_sells is not null then
    v_ret := jsonb_set(v_ret, '{line,commercial,sells}', to_jsonb(v_sells));
  end if;
  return v_ret;
end $function$
