-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two answers get one more key each; an app that does not read it says "left to deliver" as before and is refused the rest)
--
-- A credit note over goods of which only a part was delivered (#5910). It took the share of what was delivered: of 5 pieces
-- with 1 delivered, a credit note for 3 brought 0.6 of a piece back that nobody returned; of 6 with 2 delivered, one for 1 was
-- refused, for a third of a piece cannot move. And what was credited could still be delivered.
--
--   * What is credited comes first from the pieces that lie here: the ones the customer returned, then the ones that came back
--     to go again, then the ones that never left. Only what goes beyond them is fetched from the customer. Of an item made of
--     others, each part comes back for the pieces that come back.
--   * A piece that was credited before it left is not left to deliver: not on the invoice, not on its order, not in the list of
--     late orders, the backlog or the outlook of the stock. goods_credited_ahead says how many they are, and both answers that
--     a page reads carry them (`credited`).
--   * A credit note whose customer keeps the goods counts for neither, as before. A cancelled one counts no more, so what it
--     took off is left to deliver again. Movements booked before stay as they are.
--   * A delivery from an order takes its turn with a credit note over the order's invoice.

-- the text p_def with p_old replaced by p_new; null unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- a function written again with each pair of p_changes (old, new) replaced once
create or replace function pg_temp.rewrite_1589(p_function regprocedure, p_changes text[]) returns void language plpgsql as $fn$
declare v_def text := pg_get_functiondef(p_function); i int;
begin
  for i in 1 .. array_length(p_changes, 1) loop
    v_def := pg_temp.anchor_replace(v_def, p_changes[i][1], p_changes[i][2]);
    if v_def is null then raise exception '% is not the function this was written for (change %)', p_function, i using errcode = 'P0001'; end if;
  end loop;
  execute v_def;
end;
$fn$;

-- Where the pieces of one goods line of an invoice are, in the unit of the line: how many left at least once (`gone_once`),
-- how many of them lie here to go again (`again`), and how many came back for good (`back`). Goods that were sent a second
-- time count once. Of an item made of others, the part of which most came back decides.
create function public.invoice_line_goods(p_workspace_id uuid, p_invoice_id uuid, p_line text, p_quantity numeric)
returns table (sent numeric, again_all numeric, gone_once numeric, again numeric, back numeric)
language sql stable security definer set search_path = '' as $fn$
  with sold as materialized (
    select m.id, m.item_id, m.variant_id, m.quantity from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
      join public.stock_movements m on m.workspace_id = p_workspace_id and m.id = sm.movement_id
     where sm.invoice_line_id::text = p_line
  ), delivered as (
    select sum(gl.quantity) as sent, coalesce(sum(public.goods_delivery_line_again(gl)), 0) as again
      from public.goods_delivery_lines gl
     where gl.workspace_id = p_workspace_id and gl.id in (
       select gm.delivery_line_id from public.goods_delivery_movements gm join sold s on s.id = gm.movement_id where gm.workspace_id = p_workspace_id)
  ), line as (
    -- goods that left with the invoice left whole
    select coalesce(d.sent, case when exists (select 1 from sold) then p_quantity else 0 end) as sent, d.again,
           least(d.again, greatest(p_quantity - (coalesce(d.sent, 0) - d.again), 0)) as open
      from delivered d
  )
  select l.sent, l.again, least(l.sent - l.again + l.open, p_quantity), l.open,
         coalesce((select max(round(c.back * l.sent / c.sold, 6)) from (
           select sum(s.quantity) as sold, sum((select coalesce(sum(b.quantity), 0) from public.goods_movement_back(p_workspace_id, s.id) b)) as back
             from sold s group by s.item_id, s.variant_id) c), 0) - l.again
    from line l;
$fn$;
revoke execute on function public.invoice_line_goods(uuid, uuid, text, numeric) from public, anon, authenticated;

-- How much of each goods line the standing credit notes of an invoice credited, without those whose customer keeps the goods.
create function public.invoice_line_credited(p_workspace_id uuid, p_invoice_id uuid, p_line text) returns numeric
language sql stable security definer set search_path = '' as $fn$
  select coalesce(sum((l #>> '{commercial,quantity}')::numeric), 0)
    from public.invoices n cross join lateral jsonb_array_elements(n.lines) l
   where n.workspace_id = p_workspace_id and n.credit_of_invoice_id = p_invoice_id and n.voided_at is null
     and n.credit_goods ->> 'to' is distinct from 'customer' and l #>> '{commercial,credits_line_id}' = p_line;
$fn$;
revoke execute on function public.invoice_line_credited(uuid, uuid, text) from public, anon, authenticated;

-- The pieces of an invoice, or of the invoice of an order, that were credited before they left: line by line, only where there are any.
create function public.goods_credited_ahead(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
returns table (line_id text, quantity numeric)
language sql stable security definer set search_path = '' as $fn$
  select x.line_id, x.quantity from (
    select l #>> '{commercial,line_id}' as line_id,
           least(c.credited - g.back, (l #>> '{commercial,quantity}')::numeric - g.gone_once) as quantity
      from public.invoices i
     cross join lateral jsonb_array_elements(i.lines) l
     cross join lateral (select public.invoice_line_credited(p_workspace_id, i.id, l #>> '{commercial,line_id}') as credited) c
     cross join lateral public.invoice_line_goods(p_workspace_id, i.id, l #>> '{commercial,line_id}', (l #>> '{commercial,quantity}')::numeric) g
     where i.workspace_id = p_workspace_id and i.voided_at is null and l ->> 'supply' = 'goods' and c.credited > 0
       and i.id in (select c.id from public.goods_delivery_chain(p_workspace_id, p_source_kind, p_source_id) c where c.kind = 'invoice')) x
   where x.quantity > 0;
$fn$;
revoke execute on function public.goods_credited_ahead(uuid, text, uuid) from public, anon, authenticated;

-- what a credit note takes off the goods that lie here to go again: what it credits beyond the pieces that came back for good
-- restates 1510: whole
create or replace function public.goods_again_credit(p_workspace_id uuid, p_invoice_id uuid, p_credit_id uuid, p_line text, p_quantity numeric, p_credited numeric)
returns jsonb language plpgsql security definer set search_path = '' as $fn$
declare
  g record;
  v_take numeric;
  v_rest numeric;
  r record;
begin
  select * into g from public.invoice_line_goods(p_workspace_id, p_invoice_id, p_line, p_quantity);
  v_take := round(least(g.again, greatest(least(p_credited, p_quantity) - g.back, 0)), 6);
  v_rest := v_take;
  for r in select gl.id, public.goods_delivery_line_again(gl) as again
             from public.goods_delivery_lines gl join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
            where gl.workspace_id = p_workspace_id and gl.id in (
              select gm.delivery_line_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
                join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = sm.movement_id
               where sm.invoice_line_id::text = p_line)
            order by d.delivered_at desc, gl.id loop
    exit when v_rest <= 0;
    continue when r.again <= 0;
    insert into public.goods_again_credited (workspace_id, credit_invoice_id, delivery_line_id, quantity)
    values (p_workspace_id, p_credit_id, r.id, least(r.again, v_rest));
    v_rest := v_rest - least(r.again, v_rest);
  end loop;
  return jsonb_build_object('credited', v_take, 'again', g.again_all - v_take, 'gone', g.sent, 'due', g.gone_once);
end;
$fn$;
revoke execute on function public.goods_again_credit(uuid, uuid, uuid, text, numeric, numeric) from public, anon, authenticated;

select pg_temp.rewrite_1589('public.invoice_credit_goods_return(uuid, uuid, uuid, uuid)', array[
  ['    -- each component of the line comes back by the same share: a plain item is its own only one',
   '    -- of the line, what is credited beyond the pieces that never left comes back, each component of it for so many: a plain
    -- item is its own only one'],
  ['v_left := least(v_sold, case when k.composed then round(v_sold * v_credited / v_qty, 6) else v_sold * v_credited / v_qty end) - v_reversed;',
   'v_left := v_sold * greatest(least(v_credited, v_qty) - (v_qty - (v_goods ->> ''due'')::numeric), 0) / (v_goods ->> ''due'')::numeric;
    v_left := case when k.composed then round(v_left, 6) else v_left end - v_reversed;']]);

select pg_temp.rewrite_1589('public.deliver_goods_v1(uuid, text, uuid, jsonb, uuid, date, uuid)', array[
  ['    perform 1 from public.customer_orders o where o.id = p_source_id and o.workspace_id = p_workspace_id for update;
  end if;',
   '    -- its invoice first, as a credit note and a delivery from the invoice do: both say what is left
    perform 1 from public.invoices v
     where v.workspace_id = p_workspace_id
       and v.id in (select i.invoice_id from public.customer_order_invoicings i
                     where i.workspace_id = p_workspace_id and i.order_id = p_source_id)
       for update;
    perform 1 from public.customer_orders o where o.id = p_source_id and o.workspace_id = p_workspace_id for update;
  end if;'],
  ['                   where g.line_id = v_line_id), 0);
',
   '                   where g.line_id = v_line_id), 0)
      -- what was credited before it left leaves no more
      - coalesce((select a.quantity from public.goods_credited_ahead(p_workspace_id, p_source_kind, p_source_id) a
                   where a.line_id = v_line_id::text), 0);
']]);

select pg_temp.rewrite_1589('public.order_goods_left(uuid)', array[
  ['greatest((e ->> ''quantity'')::numeric - coalesce(g.delivered, 0), 0) end',
   'greatest((e ->> ''quantity'')::numeric - coalesce(g.delivered, 0) - coalesce(a.quantity, 0), 0) end'],
  ['    left join lateral public.goods_delivered(o.workspace_id, ''order'', o.id) g on g.line_id::text = e ->> ''line_id''
',
   '    left join lateral public.goods_delivered(o.workspace_id, ''order'', o.id) g on g.line_id::text = e ->> ''line_id''
    left join lateral public.goods_credited_ahead(o.workspace_id, ''order'', o.id) a on a.line_id = e ->> ''line_id''
']]);

select pg_temp.rewrite_1589('public.customer_order_delivery(public.customer_orders)', array[
  ['           greatest(coalesce(d.delivered, 0), (x.e ->> ''quantity'')::numeric - g.quantity_left) as delivered,',
   '           greatest(coalesce(d.delivered, 0), (x.e ->> ''quantity'')::numeric - g.quantity_left - coalesce(a.quantity, 0)) as delivered,
           coalesce(a.quantity, 0) as credited,'],
  ['      left join public.goods_delivered(o.workspace_id, ''order'', o.id) d on d.line_id::text = g.line_id
',
   '      left join public.goods_delivered(o.workspace_id, ''order'', o.id) d on d.line_id::text = g.line_id
      left join public.goods_credited_ahead(o.workspace_id, ''order'', o.id) a on a.line_id = g.line_id
'],
  ['''left'', trim_scale(l.still)::text,', '''left'', trim_scale(l.still)::text, ''credited'', trim_scale(l.credited)::text,']]);

select pg_temp.rewrite_1589('public.customer_order_late(public.customer_orders)', array[
  ['       and (e ->> ''quantity'')::numeric > coalesce((
             select g.delivered from public.goods_delivered(o.workspace_id, ''order'', o.id) g
              where g.line_id::text = e ->> ''line_id''), 0)
',
   '       and (e ->> ''quantity'')::numeric > coalesce((
             select g.delivered from public.goods_delivered(o.workspace_id, ''order'', o.id) g
              where g.line_id::text = e ->> ''line_id''), 0)
             + coalesce((select a.quantity from public.goods_credited_ahead(o.workspace_id, ''order'', o.id) a
                          where a.line_id = e ->> ''line_id''), 0)
']]);

select pg_temp.rewrite_1589('public.goods_delivery_facts_v1(uuid, text, uuid)', array[
  ['    ''delivered'', public.goods_delivery_tracking(p_workspace_id, p_source_kind, p_source_id))
',
   '    ''delivered'', public.goods_delivery_tracking(p_workspace_id, p_source_kind, p_source_id),
    -- how much of a line was credited before it left: it is not left to deliver
    ''credited'', coalesce((select jsonb_object_agg(a.line_id, trim_scale(a.quantity)::text)
                            from public.goods_credited_ahead(p_workspace_id, p_source_kind, p_source_id) a), ''{}''::jsonb))
']]);

select public.set_deskilo_schema_version(1589);
