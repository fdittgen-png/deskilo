-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no answer changes its shape; every app reads the right mark)
--
-- An order is late when goods are left to deliver and their day is over. The mark compared what was ordered with what was
-- delivered and credited, so goods that left with the invoice, by no delivery, counted as still to come: the order was marked
-- late while its delivery said complete. Both reads now ask what is left, as the delivery and the list of what is still to
-- deliver do: the whole order (order_goods_left), and the list read a page at a time (customer_orders_goods).

-- restates 1258
create or replace function public.customer_order_late(o public.customer_orders) returns boolean
language sql stable set search_path = public as $fn$
  select o.order_type <> 'return' and o.status in ('confirmed', 'invoiced') and exists (
    select 1 from public.customer_order_revisions r
     cross join lateral jsonb_array_elements(r.lines) e
      join public.order_goods_left(o.id) g on g.line_id = e ->> 'line_id' and g.quantity_left > 0
     where r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
       and e ->> 'supply' = 'goods'
       and coalesce(
             (select s.ship_confirmed_on from public.customer_order_ship_dates s where s.order_id = o.id and s.line_id = ''),
             (select s.ship_confirmed_on from public.customer_order_ship_dates s
               where s.order_id = o.id and s.line_id = e ->> 'line_id'),
             r.requested_on,
             public.document_day(e ->> 'requested_on')) < public.workspace_today(o.workspace_id));
$fn$;
revoke execute on function public.customer_order_late(public.customer_orders) from public, anon, authenticated;

-- the text p_def with p_old replaced by p_new; null unless p_old stands in it exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
do $do$
declare v_def text := pg_temp.anchor_replace(pg_get_functiondef('public.customer_orders_goods(uuid, uuid[])'::regprocedure),
  'bool_or(w.ordered > w.delivered + w.credited and w.due <', 'bool_or(w.still > 0 and w.due <');
begin
  if v_def is null then raise exception 'customer_orders_goods is not the function this was written for' using errcode = 'P0001'; end if;
  execute v_def;
end $do$;

select public.set_deskilo_schema_version(1601);
