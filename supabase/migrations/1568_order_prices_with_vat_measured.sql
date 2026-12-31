-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- How an order with VAT in its prices is measured.
--
--   * A supplier's bill agrees by the amount with VAT when it also agrees before VAT but for rounding: a cent for each line of the bills
--     and of what arrived. A bill of the same amount with another rate of VAT waits for a decision, as every other difference does.
--   * The limit of a link measures the price of each line as it counts: for a price with VAT, what the quantity first sent comes to before
--     VAT at both prices, and with VAT where both orders say one.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;

-- restates 1564
create or replace function public.purchase_variance(p_purchase_id uuid)
returns table (agrees boolean, expected_cents bigint)
language sql stable security definer set search_path to 'public' as $function$
  with bill as (
    select d.id, d.workspace_id, d.currency, o.id as order_id, o.currency as order_currency,
           coalesce((public.setting_value(d.workspace_id, 'purchase.variance_tolerance_percent') #>> '{}')::numeric, 0) as tolerance
      from public.purchase_documents d
      join public.purchase_orders o on o.id = d.purchase_order_id and o.workspace_id = d.workspace_id
     where d.id = p_purchase_id
  ), papers as (
    -- this bill and the approved ones before it, each less its credit notes, before VAT and with it, and how many lines they have
    select b.id = d.id as this, public.purchase_billed_net_cents(b.id) as net, w.gross, w.lines
      from bill d join public.purchase_documents b on b.workspace_id = d.workspace_id and b.purchase_order_id = d.order_id
     cross join lateral (select coalesce(sum(case when k.id = b.id then x.gross_cents else -x.gross_cents end), 0) as gross, count(*) as lines
              from public.purchase_documents k join public.purchase_lines x on x.purchase_id = k.id
             where k.id = b.id or k.original_document_id = b.id and k.kind = 'credit_note' and k.state = 'approved') w
     where b.id = d.id or b.kind = 'bill' and b.state = 'approved'
  ), said as (
    select sum(p.net) filter (where p.this) as net, sum(p.gross) filter (where p.this) as gross, sum(p.lines) as lines,
           coalesce(sum(p.net) filter (where not p.this), 0) as net_before, coalesce(sum(p.gross) filter (where not p.this), 0) as gross_before from papers p
  ), arrived as (
    -- the amount with VAT is one the order names only where every price of what arrived has it
    select case when bool_and(l.price_gross) then sum((public.purchase_order_line_amounts(l, l.received_quantity)).gross) end as gross, count(*) as lines
      from bill d join public.purchase_order_lines l on l.order_id = d.order_id and l.received_quantity > 0
  )
  select d.order_currency = d.currency
           and (abs(s.net - x.net) * 100 <= d.tolerance * x.net
             -- beyond the rounding of each line, the amount before VAT differs because the bill has another rate
             or coalesce(abs(s.gross - x.gross) * 100 <= d.tolerance * x.gross and abs(s.net - x.net) * 100 <= d.tolerance * x.net + 100 * (s.lines + a.lines), false)),
         x.net
    from bill d cross join said s cross join arrived a
   cross join lateral (select greatest(public.purchase_order_expected_cents(d.order_id) - s.net_before, 0)::bigint as net,
                              case when a.gross is not null then greatest(a.gross - s.gross_before, 0) end as gross) x;
$function$;
revoke execute on function public.purchase_variance(uuid) from public, anon, authenticated;

do $patch$
declare v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.interworkspace_weigh(interworkspace_orders,text,jsonb,jsonb)'::regprocedure),
    $a$  return v_limit;
-- terms that are not written as terms$a$,
    $n$  -- a price with VAT in it by itself as well, in what the quantity first sent comes to: before VAT, and with it where both say one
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
-- terms that are not written as terms$n$);
  if v_def is null then raise exception 'interworkspace_weigh is not as expected' using errcode = 'DKN02'; end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1568);
