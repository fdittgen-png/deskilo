-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_weigh(p_order interworkspace_orders, p_side text, p_terms jsonb, p_limit jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_first jsonb := p_order.payload;
  v_first_side text := case p_order.origin when 'purchase_order' then 'buyer' else 'seller' end;
  v_other_side text := case p_side when 'seller' then 'buyer' else 'seller' end;
  v_limit jsonb := coalesce(p_limit, '{}');
  v_percent numeric := (p_limit ->> 'percent')::numeric;
  v_cents bigint := (p_limit ->> 'cents')::bigint;
  v_was numeric;
  v_now numeric;
  -- what the terms of an order are made of; anything else that differs is something no limit measures
  c_terms constant text[] := '{reference,issued_on,valid_until,wanted_on,currency,net_cents,lines}';
  c_line constant text[] := '{id,description,quantity,unit,unit_price_cents,article_code,variant,service,several_codes,code_of_item,price_with_vat}';
  f record;
  x record;
begin
  select * into f from public.interworkspace_firm(p_order, v_other_side);
  if f.terms is not null and p_terms - c_terms = '{}' and public.interworkspace_agree(p_order,
       case p_side when 'seller' then p_terms else f.terms end - 'wanted_on', case p_side when 'seller' then f.terms else p_terms end - 'wanted_on') then
    return '{}';
  end if;
  if v_percent is null and v_cents is null then return jsonb_build_object('asks', 'no_limit'); end if;
  if p_terms ->> 'currency' is distinct from v_first ->> 'currency' then return v_limit || jsonb_build_object('asks', 'currency'); end if;
  -- what the lines cost, worked out here; what the terms say of it has to be the same
  select sum(public.interworkspace_line_net(e)) into v_was from jsonb_array_elements(v_first -> 'lines') e;
  select sum(public.interworkspace_line_net(e)) into v_now from jsonb_array_elements(p_terms -> 'lines') e;
  if p_terms - c_terms <> v_first - c_terms or f.terms is null and f.state not in ('none', 'draft') then
    return v_limit || jsonb_build_object('asks', 'unknown');
  end if;
  for x in select c.was, c.now, c.same from public.interworkspace_compared(p_order, v_first_side, v_first, p_side, p_terms) c
           union all
           select c.was, c.now, c.same from public.interworkspace_compared(p_order, v_other_side, f.terms, p_side, p_terms) c where f.terms is not null loop
    if not x.same then
      return v_limit || jsonb_build_object('asks', case when x.was is null then 'line_new' when x.now is null then 'line_gone' else 'thing' end,
        'line', coalesce(x.now, x.was) ->> 'description');
    end if;
    if x.was - c_line <> x.now - c_line or x.now ->> 'quantity' is null or x.was ->> 'quantity' is null or x.now ->> 'unit_price_cents' is null
       or x.was ->> 'unit_price_cents' is null then
      return v_limit || jsonb_build_object('asks', 'unknown', 'line', x.now ->> 'description');
    end if;
  end loop;
  if v_was is null or v_now is null or v_was is distinct from (v_first ->> 'net_cents')::numeric or v_now is distinct from (p_terms ->> 'net_cents')::numeric then
    return v_limit || jsonb_build_object('asks', 'unknown');
  end if;
  if abs(v_now - v_was) * 100 > v_was * v_percent or abs(v_now - v_was) > v_cents then
    return v_limit || jsonb_build_object('asks', 'total', 'was', v_was, 'now', v_now,
      'over', case when abs(v_now - v_was) * 100 > v_was * v_percent then 'percent' else 'cents' end);
  end if;
  -- each of the two of a line by itself, in money with the other as it was first sent: a dearer price is not made up for by fewer pieces
  for x in select c.was, c.now, k.key, (c.was ->> k.times)::numeric as times from public.interworkspace_compared(p_order, v_first_side, v_first, p_side, p_terms) c
           cross join (values (1, 'unit_price_cents', 'quantity'), (2, 'quantity', 'unit_price_cents')) k(n, key, times) order by k.n loop
    v_was := (x.was ->> x.key)::numeric;
    v_now := (x.now ->> x.key)::numeric;
    if abs(v_now - v_was) * 100 > v_was * v_percent or abs(v_now - v_was) * x.times > v_cents then
      return v_limit || jsonb_build_object('asks', case x.key when 'quantity' then 'quantity' else 'price' end, 'line', x.now ->> 'description',
        'was', trim_scale(v_was), 'now', trim_scale(v_now),
        'over', case when abs(v_now - v_was) * 100 > v_was * v_percent then 'percent' else 'cents' end);
    end if;
  end loop;
  -- a price with VAT in it by itself as well, in what the quantity first sent comes to: before VAT, and with it where both say one
  for x in select c.now, k.was as amount_was, k.now as amount_now, (c.was ->> 'quantity')::numeric as pieces
             from public.interworkspace_compared(p_order, v_first_side, v_first, p_side, p_terms) c
            cross join lateral (values
              (1, public.interworkspace_line_net(c.was), public.interworkspace_line_net(c.now || jsonb_build_object('quantity', c.was -> 'quantity'))),
              (2, (c.was #>> '{price_with_vat,cents}')::numeric * (c.was ->> 'quantity')::numeric, (c.now #>> '{price_with_vat,cents}')::numeric * (c.was ->> 'quantity')::numeric)) k(n, was, now)
            where (c.was ? 'price_with_vat' or c.now ? 'price_with_vat') and k.was is not null and k.now is not null order by k.n loop
    if abs(x.amount_now - x.amount_was) * 100 > x.amount_was * v_percent or abs(x.amount_now - x.amount_was) > v_cents then
      return v_limit || jsonb_build_object('asks', 'price', 'line', x.now ->> 'description',
        'was', round(x.amount_was / nullif(x.pieces, 0)), 'now', round(x.amount_now / nullif(x.pieces, 0)),
        'over', case when abs(x.amount_now - x.amount_was) * 100 > x.amount_was * v_percent then 'percent' else 'cents' end);
    end if;
  end loop;
  return v_limit;
-- terms that are not written as terms are nothing to measure by
exception when data_exception then
  return v_limit || jsonb_build_object('asks', 'unknown');
end;
$function$
