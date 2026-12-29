-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new functions, one of them for apps; restated bodies; no table, no column)
-- An app of the last release sends no answer when it cancels a credit note: its goods stay where they are, as before.
--
-- Cancelling a credit note says where the goods are that came in with it: they went out again, or they stay here and are open
-- on their delivery again. What comes back and goes out more than once is counted by what is really with the customer.

-- ── what is out and what is back ─────────────────────────────────────────
-- What came back of the goods of a movement and is still back. A corrected return puts goods out again by a movement of its
-- own, and they may come back from there once more, so the chain is followed to its end. In plpgsql, which keeps its plan: every
-- line that came back asks this, and a function in plain SQL is planned again for each.
create or replace function public.goods_movement_back(p_workspace_id uuid, p_movement_id uuid)
returns table (quantity numeric, goods_again boolean) language plpgsql stable security definer set search_path to '' as $function$
begin
  return query with recursive went as (
    select p_movement_id as id
    union
    select c.movement_id from went w
      join public.stock_reversals r on r.workspace_id = p_workspace_id and r.source_movement_id = w.id
      join public.stock_reversals c on c.workspace_id = p_workspace_id and c.source_movement_id = r.movement_id and c.kind = 'correction'
  )
  select r.quantity - coalesce((select sum(c.quantity) from public.stock_reversals c
                                 where c.workspace_id = p_workspace_id and c.source_movement_id = r.movement_id), 0), r.goods_again
    from went w join public.stock_reversals r on r.workspace_id = p_workspace_id and r.source_movement_id = w.id;
end;
$function$;
revoke execute on function public.goods_movement_back(uuid, uuid) from public, anon, authenticated;
-- The movement by which the goods of a movement first left, however often they came back and went out since; a movement that
-- reverses nothing is its own.
create or replace function public.goods_first_left(p_workspace_id uuid, p_movement_id uuid)
returns uuid language sql stable security definer set search_path to '' as $function$
  with recursive up as (
    select p_movement_id as id, 0 as step
    union all
    select r.source_movement_id, up.step + 1 from up join public.stock_reversals r on r.workspace_id = p_workspace_id and r.movement_id = up.id
  )
  select up.id from up order by up.step desc limit 1;
$function$;
revoke execute on function public.goods_first_left(uuid, uuid) from public, anon, authenticated;
-- The named pieces a movement brought to its place that are there and were not taken away from it again by a reversal.
create or replace function public.stock_movement_pieces_left(p_workspace_id uuid, p_movement_id uuid)
returns table (unit_id uuid) language sql stable security definer set search_path to '' as $function$
  select mu.unit_id from public.stock_movements m
    join public.stock_movement_units mu on mu.movement_id = m.id
    join public.stock_tagged_units tu on tu.workspace_id = p_workspace_id and tu.id = mu.unit_id and tu.location_id = m.to_location_id
   where m.workspace_id = p_workspace_id and m.id = p_movement_id
     and not exists (select 1 from public.stock_reversals r join public.stock_movement_units ru on ru.movement_id = r.movement_id
                      where r.workspace_id = p_workspace_id and r.source_movement_id = m.id and ru.unit_id = mu.unit_id);
$function$;
revoke execute on function public.stock_movement_pieces_left(uuid, uuid) from public, anon, authenticated;

-- restates 1486
create or replace FUNCTION public.goods_movement_again(p_workspace_id uuid, p_movement_id uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(sum(b.quantity), 0) from public.goods_movement_back(p_workspace_id, p_movement_id) b where b.goods_again;
$function$;
revoke execute on function public.goods_movement_again(uuid, uuid) from public, anon, authenticated;

-- restates 1442
create or replace FUNCTION public.goods_delivery_line_back(p_line goods_delivery_lines)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select round(p_line.quantity * coalesce(min(g.back / g.gone), 0), 6)
    from (select sum(m.quantity) as gone, sum(b.back) as back
            from public.goods_delivery_movements gm
            join public.stock_movements m on m.workspace_id = gm.workspace_id and m.id = gm.movement_id
           cross join lateral (select coalesce(sum(x.quantity), 0) as back from public.goods_movement_back(m.workspace_id, m.id) x) b
           where gm.workspace_id = p_line.workspace_id and gm.delivery_line_id = p_line.id
           group by m.item_id, m.variant_id) g;
$function$;
revoke execute on function public.goods_delivery_line_back(goods_delivery_lines) from public, anon, authenticated;

-- restates 1486
create or replace FUNCTION public.goods_delivered(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS TABLE(line_id uuid, delivered numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select gl.line_id, sum(gl.quantity - case when exists (
           select 1 from public.goods_delivery_movements gm
             join public.stock_reversals r on r.workspace_id = gm.workspace_id and r.source_movement_id = gm.movement_id
            where gm.workspace_id = gl.workspace_id and gm.delivery_line_id = gl.id)
         then public.goods_delivery_line_again(gl) else 0 end)
    from public.goods_delivery_chain(p_workspace_id, p_source_kind, p_source_id) c
    join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.source_kind = c.kind and d.source_id = c.id
    join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
   group by gl.line_id
$function$;
revoke execute on function public.goods_delivered(uuid, text, uuid) from public, anon, authenticated;

-- restates 1486
create or replace FUNCTION public.goods_again_movements(p_workspace_id uuid, p_kind text, p_lines jsonb)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select distinct public.goods_first_left(p_workspace_id, (e ->> 'source_movement_id')::uuid)
    from jsonb_array_elements(p_lines) e
    left join public.stock_reversals r on p_kind = 'correction' and r.workspace_id = p_workspace_id
     and r.movement_id = (e ->> 'source_movement_id')::uuid and r.goods_again
   where r.id is not null or p_kind = 'customer' and e -> 'again' = 'true'::jsonb;
$function$;
revoke execute on function public.goods_again_movements(uuid, text, jsonb) from public, anon, authenticated;

-- restates 1486
create or replace FUNCTION public.goods_may_go_again(p_workspace_id uuid, p_movement_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.feature_effective(p_workspace_id, 'goodsDelivery') is true and exists (
    select 1 from public.goods_delivery_movements gm
      join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
      join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
     where gm.workspace_id = p_workspace_id and gm.movement_id = public.goods_first_left(p_workspace_id, p_movement_id)
       and public.goods_again_closed(d.workspace_id, d.source_kind, d.source_id) is null);
$function$;
revoke execute on function public.goods_may_go_again(uuid, uuid) from public, anon, authenticated;

-- restates 1486
create or replace FUNCTION public.goods_again_room(p_workspace_id uuid, p_movement_id uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with sale as materialized (
    select gl.id, gl.line_id, gl.quantity, d.source_kind, d.source_id, m.item_id, m.variant_id
      from public.goods_delivery_movements gm
      join public.stock_movements m on m.workspace_id = gm.workspace_id and m.id = gm.movement_id
      join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
      join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
     where gm.workspace_id = p_workspace_id and gm.movement_id = public.goods_first_left(p_workspace_id, p_movement_id) limit 1
  ), part as materialized (
    select s.*, a.order_id, a.purchase_line_id, a.accepted
      from sale s cross join lateral public.goods_again_accepted(p_workspace_id, s.source_kind, s.source_id, s.line_id) a
  ), room as (
    select g.gone, g.again, round((
             (select coalesce(sum((e ->> 'quantity')::numeric), 0) from public.interworkspace_deliveries t cross join lateral jsonb_array_elements(t.lines) e
               where t.order_id = p.order_id and e ->> 'line' = p.purchase_line_id::text)
             - p.accepted
             - (select coalesce(sum(public.goods_delivery_line_again(o) + coalesce((
                         select sum(c.quantity) from public.goods_again_credited c join public.invoices n on n.id = c.credit_invoice_id
                          where c.workspace_id = o.workspace_id and c.delivery_line_id = o.id and n.voided_at is null), 0)), 0)
                  from public.interworkspace_deliveries t join public.goods_delivery_lines o on o.workspace_id = p_workspace_id and o.delivery_id = t.delivery_id
                 where t.order_id = p.order_id and o.line_id = p.line_id and o.id <> p.id)
           ) * g.gone / p.quantity - g.again, 6) as quantity
      from part p cross join lateral (
        select sum(m.quantity) as gone, sum(public.goods_movement_again(m.workspace_id, m.id)) as again
          from public.goods_delivery_movements gm join public.stock_movements m on m.workspace_id = gm.workspace_id and m.id = gm.movement_id
         where gm.workspace_id = p_workspace_id and gm.delivery_line_id = p.id and m.item_id = p.item_id and m.variant_id is not distinct from p.variant_id) g
  )
  select case when r.quantity > 0 and r.quantity < r.gone - r.again and public.goods_again_whole(p_workspace_id, p_movement_id) then 0 else r.quantity end from room r;
$function$;
revoke execute on function public.goods_again_room(uuid, uuid) from public, anon, authenticated;

-- restates 1486
create or replace FUNCTION public.goods_again_whole(p_workspace_id uuid, p_movement_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select exists (
    select 1 from public.goods_delivery_movements gm
      join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
      join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
     cross join lateral jsonb_array_elements(public.goods_delivery_source_lines(p_workspace_id, d.source_kind, d.source_id)) x
     where gm.workspace_id = p_workspace_id and gm.movement_id = public.goods_first_left(p_workspace_id, p_movement_id)
       and x #>> '{commercial,line_id}' = gl.line_id::text and jsonb_typeof(x #> '{stock,units}') = 'array');
$function$;
revoke execute on function public.goods_again_whole(uuid, uuid) from public, anon, authenticated;

-- restates 1442
create or replace FUNCTION public.interworkspace_orders_moved(p_workspace_id uuid, p_movements uuid[])
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select distinct x from public.goods_delivery_movements gm
    join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
    join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
   cross join lateral public.interworkspace_orders_of(d.workspace_id, d.source_kind, d.source_id) x
   where gm.workspace_id = p_workspace_id
     and gm.movement_id in (select public.goods_first_left(p_workspace_id, m) from unnest(p_movements) m);
$function$;
revoke execute on function public.interworkspace_orders_moved(uuid, uuid[]) from public, anon, authenticated;

-- ── the goods of a credit note ────────────────────────────────────────────
-- What a credit note's own return brought in, movement by movement: the line of the note, the movement the goods first left by,
-- and how much of it is still here.
create or replace function public.credit_note_goods_back(p_workspace_id uuid, p_credit_id uuid)
returns table (reversal_id uuid, movement_id uuid, sale_id uuid, line_id text, still numeric) language sql stable security definer set search_path to '' as $function$
  select r.id, m.id, public.goods_first_left(p_workspace_id, m.id), m.invoice_line_id::text,
         r.quantity - coalesce((select sum(c.quantity) from public.stock_reversals c
                                 where c.workspace_id = p_workspace_id and c.source_movement_id = m.id), 0)
    from public.stock_reversals r join public.stock_movements m on m.workspace_id = r.workspace_id and m.id = r.movement_id
   where r.workspace_id = p_workspace_id and r.return_id = md5('invoice_credit_return:' || p_credit_id::text)::uuid;
$function$;
revoke execute on function public.credit_note_goods_back(uuid, uuid) from public, anon, authenticated;
-- The lines of a credit note whose goods are here, in the unit of the line, with the place they lie at and whether they can be
-- sent again when the note is cancelled. The question reads it and the cancellation decides by it, so both say the same.
-- Not sent again: goods that left on no delivery, goods the linked buyer accepted, a part of a line whose pieces are named.
create or replace function public.credit_note_goods_lines(p_workspace_id uuid, p_credit_id uuid)
returns table (line_id text, name text, unit text, quantity numeric, place text, may_go_again boolean, closed_order_id uuid, closed_order text) language sql stable security definer set search_path to '' as $function$
  with note as (
    select i.credit_of_invoice_id as invoice_id, l.e as line, l.n, l.e #>> '{commercial,line_id}' as line_id, l.e #>> '{commercial,credits_line_id}' as sold_id
      from public.invoices i cross join lateral jsonb_array_elements(i.lines) with ordinality l (e, n)
     where i.id = p_credit_id and i.workspace_id = p_workspace_id and i.credit_of_invoice_id is not null
  ), back as materialized (
    select b.*, m.item_id, m.variant_id, m.to_location_id
      from public.credit_note_goods_back(p_workspace_id, p_credit_id) b
      join public.stock_movements m on m.workspace_id = p_workspace_id and m.id = b.movement_id
     where b.still > 0
  ), part as materialized (
    -- each item of each delivery the goods had left on: what left, what is open again already, what would be
    select b.line_id, gl.id, gl.line_id as sold_id, gl.quantity, d.source_kind, d.source_id, min(b.sale_id::text)::uuid as sale_id,
           sum(b.still) as still, g.gone, g.again
      from back b
      join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = b.sale_id
      join public.goods_delivery_lines gl on gl.workspace_id = p_workspace_id and gl.id = gm.delivery_line_id
      join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.id = gl.delivery_id
     cross join lateral (
       select sum(y.quantity) as gone, sum(public.goods_movement_again(p_workspace_id, y.id)) as again
         from public.goods_delivery_movements z join public.stock_movements y on y.workspace_id = p_workspace_id and y.id = z.movement_id
        where z.workspace_id = p_workspace_id and z.delivery_line_id = gl.id and y.item_id = b.item_id and y.variant_id is not distinct from b.variant_id) g
     group by b.line_id, gl.id, gl.line_id, gl.quantity, d.source_kind, d.source_id, b.item_id, b.variant_id, g.gone, g.again
  ), opened as (
    select x.source_id, x.sold_id, sum(x.quantity) as quantity
      from (select p.source_id, p.sold_id, p.id, p.quantity * min(p.still / p.gone) as quantity from part p group by p.source_id, p.sold_id, p.id, p.quantity) x
     group by x.source_id, x.sold_id
  ), refused as (
    select b.line_id from back b
     where not exists (select 1 from public.goods_delivery_movements gm where gm.workspace_id = p_workspace_id and gm.movement_id = b.sale_id)
    union
    select p.line_id from part p join opened o on o.source_id = p.source_id and o.sold_id = p.sold_id
     where public.goods_again_closed(p_workspace_id, p.source_kind, p.source_id) is not distinct from 'cancelled'
        or public.goods_again_room(p_workspace_id, p.sale_id) < round(o.quantity * p.gone / p.quantity, 6)
        or public.goods_again_whole(p_workspace_id, p.sale_id) and (p.still + p.again <> p.gone
           or exists (select 1 from public.goods_again_credited c join public.invoices i on i.id = c.credit_invoice_id
                       where c.workspace_id = p_workspace_id and c.delivery_line_id = p.id and i.voided_at is null and i.id <> p_credit_id))
  )
  select n.line_id, coalesce(s.name, n.line ->> 'description', ''), coalesce(n.line #>> '{commercial,unit,label}', ''),
         round(coalesce(t.quantity, w.quantity) * h.share, 6), h.place,
         public.feature_effective(p_workspace_id, 'goodsDelivery') is true and not exists (select 1 from refused r where r.line_id = n.line_id),
         c.id, c.reference
    from note n
    left join public.services s on s.workspace_id = p_workspace_id and s.id = (n.line #>> '{stock,item_id}')::uuid
    -- the quantity of the line it credits, on deliveries of their own what was delivered of it, by the share that is here
   cross join lateral (
     select (l #>> '{commercial,quantity}')::numeric as quantity from public.invoices i cross join lateral jsonb_array_elements(i.lines) l
      where i.id = n.invoice_id and i.workspace_id = p_workspace_id and l #>> '{commercial,line_id}' = n.sold_id) w
   cross join lateral (
     select sum(gl.quantity) as quantity from public.goods_delivery_lines gl
      where gl.workspace_id = p_workspace_id and gl.id in (
        select gm.delivery_line_id from public.invoice_sale_movements(p_workspace_id, n.invoice_id) sm
          join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = sm.movement_id
         where sm.invoice_line_id::text = n.sold_id)) t
   cross join lateral (
     select min(k.still / k.sold) as share,
            (select string_agg(distinct coalesce(nullif(l.name, ''), l.code), ', ') from back b join public.stock_locations l on l.workspace_id = p_workspace_id and l.id = b.to_location_id
              where b.line_id = n.line_id) as place
       from (select sum(b.still) as still, (
               select sum(m.quantity) from public.invoice_sale_movements(p_workspace_id, n.invoice_id) sm
                 join public.stock_movements m on m.workspace_id = p_workspace_id and m.id = sm.movement_id
                where sm.invoice_line_id::text = n.sold_id and m.item_id = b.item_id and m.variant_id is not distinct from b.variant_id) as sold
               from back b where b.line_id = n.line_id group by b.item_id, b.variant_id) k) h
    left join lateral (
      select o.id, o.reference from part p cross join lateral public.goods_again_documents(p_workspace_id, p.source_kind, p.source_id) x
        join public.customer_orders o on o.workspace_id = p_workspace_id and o.id = x.id and x.kind = 'order'
       where p.line_id = n.line_id and o.closed_at is not null order by o.id limit 1) c on true
   where n.line_id in (select b.line_id from back b)
   order by n.n;
$function$;
revoke execute on function public.credit_note_goods_lines(uuid, uuid) from public, anon, authenticated;

-- What the question of a cancellation asks: the goods that came in with a credit note and are here. Nothing for a document that
-- is no credit note, or is cancelled already.
create or replace function public.credit_note_goods_v1(p_workspace_id uuid, p_invoice_id uuid)
returns jsonb language plpgsql stable security definer set search_path to '' as $function$
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'issueInvoices') then 'issueInvoices' else 'viewFinances' end,
    null, 'not allowed to read the goods of a credit note', null, null);
  return coalesce((select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('line_id', g.line_id, 'name', g.name, 'quantity', trim_scale(g.quantity)::text,
             'unit', g.unit, 'place', coalesce(g.place, ''), 'may_go_again', g.may_go_again,
             'closed_order', case when g.may_go_again then g.closed_order end)))
      from public.credit_note_goods_lines(p_workspace_id, p_invoice_id) g
     where exists (select 1 from public.invoices i where i.id = p_invoice_id and i.workspace_id = p_workspace_id and i.voided_at is null)), '[]'::jsonb);
end;
$function$;
revoke execute on function public.credit_note_goods_v1(uuid, uuid) from public, anon;
grant execute on function public.credit_note_goods_v1(uuid, uuid) to authenticated;

-- restates 0867
create or replace FUNCTION public.stock_returns_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' and not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    return old;
  end if;
  -- the one exception: goods nobody was asked about are open on their delivery again, said by stock_reversals_go_again alone
  if tg_op = 'UPDATE' and tg_table_name = 'stock_reversals' and current_setting('deskilo.goods_go_again', true) = 'on' then
    if to_jsonb(old) -> 'goods_again' = 'null'::jsonb and to_jsonb(new) -> 'goods_again' = 'true'::jsonb
       and to_jsonb(new) - array['goods_again', 'modified_by_user', 'modified_datetime'] = to_jsonb(old) - array['goods_again', 'modified_by_user', 'modified_datetime'] then
      return new;
    end if;
  end if;
  raise exception 'a return is never edited or deleted: a mistake is a correction' using errcode = 'DKG08';
end;
$function$;
revoke execute on function public.stock_returns_append_only() from public, anon, authenticated;

-- The one change a recorded return takes: goods nobody was asked about are open on their delivery again. Never back, and no
-- other command does it.
create or replace function public.stock_reversals_go_again(p_workspace_id uuid, p_reversal_ids uuid[])
returns void language plpgsql security definer set search_path to '' as $function$
begin
  perform set_config('deskilo.goods_go_again', 'on', true);
  update public.stock_reversals r set goods_again = true
   where r.workspace_id = p_workspace_id and r.id = any (p_reversal_ids) and r.goods_again is null;
  perform set_config('deskilo.goods_go_again', 'off', true);
end;
$function$;
revoke execute on function public.stock_reversals_go_again(uuid, uuid[]) from public, anon, authenticated;

-- A closed order takes deliveries again. The revision its closing wrote stays in force, so only goods that came back are open
-- and not the rest that was closed. The closing and its reason are kept in the event this writes; the history tells both.
create or replace function public.customer_order_open_again(p_workspace_id uuid, p_actor uuid, p_order_id uuid, p_credit_id uuid)
returns void language plpgsql security definer set search_path to '' as $function$
begin
  -- the event is about the person who did it: a member who is the customer reads nothing of it
  perform public.record_applied_event(p_workspace_id, 'invoice_void', p_actor, p_actor, jsonb_build_object(
      'invoice_id', i.id, 'number', i.number, 'amount_cents', abs(i.total_cents),
      'order_opened_again', jsonb_build_object('order_id', o.id, 'number', o.reference, 'at', o.closed_at,
        'by', o.closed_by_member_id, 'revision', o.closed_revision, 'reason', o.close_reason)))
     from public.customer_orders o join public.invoices i on i.id = p_credit_id and i.workspace_id = o.workspace_id
    where o.id = p_order_id and o.workspace_id = p_workspace_id and o.closed_at is not null;
  update public.customer_orders o
     set closed_at = null, close_reason = '', closed_by_member_id = null, closed_revision = null, close_request_id = null,
         closed_ordered = null, closed_delivered = null
   where o.id = p_order_id and o.workspace_id = p_workspace_id and o.closed_at is not null;
end;
$function$;
revoke execute on function public.customer_order_open_again(uuid, uuid, uuid, uuid) from public, anon, authenticated;
-- Opened again, an order says nothing new to a linked business: its terms are what they were. The goods that are sent again are told
-- with the deliveries.
create or replace trigger customer_orders_interworkspace_changed after update of status, closed_at on public.customer_orders
  for each row when ((new.status = 'cancelled' and old.status <> 'cancelled' or new.status = 'confirmed' and old.status in ('draft', 'confirmed'))
    and not (new.status = old.status and old.closed_at is not null and new.closed_at is null))
  execute function public.interworkspace_sale_changed();

-- Carries out what a person said of the goods of a credit note that is cancelled. 'gone': they go back to the customer from the
-- place they came to, the same lots, variants and pieces, recorded as the correction of the note's return. 'here': nothing
-- moves; what can be sent again is open on its delivery, and its closed order with it.
create or replace function public.credit_note_goods_settle(p_workspace_id uuid, p_actor uuid, p_credit_id uuid, p_goods jsonb)
returns void language plpgsql security definer set search_path to '' as $function$
declare
  v_documents uuid[];
  v_open uuid[];
  v_orders uuid[];
  v_order uuid;
  v_return uuid := md5('credit_note_goods_gone:' || p_credit_id::text)::uuid;
  v_rows jsonb := '[]'::jsonb;
  v_parts jsonb;
  v_moved jsonb;
  g record;
begin
  -- the documents, the items, the movements, each in id order, as a return by the stock door takes them; then the buyers' orders
  select array_agg(distinct x.id) into v_documents
    from public.credit_note_goods_back(p_workspace_id, p_credit_id) b
    join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = b.sale_id
    join public.goods_delivery_lines gl on gl.workspace_id = p_workspace_id and gl.id = gm.delivery_line_id
    join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.id = gl.delivery_id
   cross join lateral public.goods_again_documents(p_workspace_id, d.source_kind, d.source_id) x;
  perform 1 from public.invoices i where i.workspace_id = p_workspace_id and i.id = any (v_documents) order by i.id for update;
  perform 1 from public.customer_orders o where o.workspace_id = p_workspace_id and o.id = any (v_documents) order by o.id for update;
  perform 1 from public.services s where s.workspace_id = p_workspace_id and s.id in (
    select m.item_id from public.credit_note_goods_back(p_workspace_id, p_credit_id) b join public.stock_movements m on m.id = b.movement_id) order by s.id for update;
  perform 1 from public.stock_movements m where m.workspace_id = p_workspace_id and m.id in (
    select unnest(array[b.movement_id, b.sale_id]) from public.credit_note_goods_back(p_workspace_id, p_credit_id) b) order by m.id for update;
  perform 1 from public.purchase_orders p where p.id in (
    select a.purchase_order_id from public.credit_note_goods_back(p_workspace_id, p_credit_id) b
      join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = b.sale_id
      join public.goods_delivery_lines gl on gl.workspace_id = p_workspace_id and gl.id = gm.delivery_line_id
      join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.id = gl.delivery_id
     cross join lateral public.goods_again_accepted(p_workspace_id, d.source_kind, d.source_id, gl.line_id) a) order by p.id for update;

  perform public.invoice_goods_answers_check(p_workspace_id, p_credit_id, p_goods);
  select array_agg(distinct b.reversal_id), array_agg(distinct x.closed_order_id) filter (where x.closed_order_id is not null) into v_open, v_orders
    from public.credit_note_goods_lines(p_workspace_id, p_credit_id) x
    join public.credit_note_goods_back(p_workspace_id, p_credit_id) b on b.line_id = x.line_id and b.still > 0
   where x.may_go_again and exists (select 1 from jsonb_array_elements(p_goods) a where a ->> 'line_id' = x.line_id and a ->> 'goods' = 'here');

  for g in select x.* from public.credit_note_goods_lines(p_workspace_id, p_credit_id) x
            where exists (select 1 from jsonb_array_elements(p_goods) a where a ->> 'line_id' = x.line_id and a ->> 'goods' = 'gone') order by x.line_id loop
    begin
      select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('item_id', m.item_id, 'variant_id', m.variant_id, 'lot_id', m.lot_id,
               'from', m.to_location_id, 'to', m.from_location_id, 'quantity', trim_scale(b.still)::text, 'line_no', b.no, 'expired_ack', true,
               'units', u.units)) order by b.no),
             bool_or(u.units is not null and jsonb_array_length(u.units) <> b.still
                     or u.units is null and exists (select 1 from public.stock_movement_units mu where mu.movement_id = m.id))::text::jsonb
        into v_parts, v_moved
        from (select y.*, row_number() over (order by y.movement_id) as no
                from public.credit_note_goods_back(p_workspace_id, p_credit_id) y where y.line_id = g.line_id and y.still > 0) b
        join public.stock_movements m on m.workspace_id = p_workspace_id and m.id = b.movement_id
       cross join lateral (select jsonb_agg(jsonb_build_object('piece_id', l.unit_id) order by l.unit_id) as units
                             from public.stock_movement_pieces_left(p_workspace_id, m.id) l) u;
      -- a named piece that is not at the place any more
      if v_moved = 'true'::jsonb then
        raise exception 'pieces are not there' using errcode = 'DKG22';
      end if;
      v_moved := public.stock_apply_lines(p_workspace_id, p_actor, md5('credit_note_goods_gone:' || p_credit_id::text || ':' || g.line_id)::uuid,
        v_parts, 'correction', now(), jsonb_build_object('invoice_id', p_credit_id), 'return');
    exception when sqlstate 'DKG03' or sqlstate 'DKG05' or sqlstate 'DKG22' or sqlstate 'DKG23' or sqlstate 'DKG25' or sqlstate 'DKG26' then
      raise exception 'the goods of this credit note are not at their place any more' using errcode = 'DKI04',
        detail = jsonb_build_object('reason', 'goods_not_there', 'goods', g.name, 'place', coalesce(g.place, ''))::text;
    end;
    select v_rows || jsonb_agg(jsonb_build_object('source', b.movement_id, 'movement', mv ->> 'id', 'quantity', trim_scale(b.still)::text,
             'line', md5('credit_note_goods_gone_line:' || p_credit_id::text || ':' || b.movement_id::text)::uuid) order by b.no) into v_rows
      from (select y.*, row_number() over (order by y.movement_id) as no
              from public.credit_note_goods_back(p_workspace_id, p_credit_id) y where y.line_id = g.line_id and y.still > 0) b
      join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = b.no;
  end loop;
  if jsonb_array_length(v_rows) > 0 then
    insert into public.stock_returns (workspace_id, return_id, kind, digest, request_id, actor_member_id, occurred_at, result)
    values (p_workspace_id, v_return, 'correction', md5('credit_note_goods_gone:' || p_credit_id::text), v_return, p_actor, now(),
            jsonb_build_object('return_id', v_return, 'kind', 'correction', 'invoice_id', p_credit_id, 'lines', (
              select jsonb_agg(jsonb_build_object('return_line_id', x ->> 'line', 'movement_id', x ->> 'movement',
                       'source_movement_id', x ->> 'source', 'quantity', x ->> 'quantity')) from jsonb_array_elements(v_rows) x)));
    insert into public.stock_reversals (workspace_id, return_id, return_line_id, kind, source_movement_id, movement_id, quantity)
    select p_workspace_id, v_return, (x ->> 'line')::uuid, 'correction', (x ->> 'source')::uuid, (x ->> 'movement')::uuid, (x ->> 'quantity')::numeric
      from jsonb_array_elements(v_rows) x;
  end if;
  perform public.stock_reversals_go_again(p_workspace_id, v_open);
  foreach v_order in array coalesce(v_orders, '{}') loop
    perform public.customer_order_open_again(p_workspace_id, p_actor, v_order, p_credit_id);
  end loop;
end;
$function$;
revoke execute on function public.credit_note_goods_settle(uuid, uuid, uuid, jsonb) from public, anon, authenticated;

-- restates 1504
create or replace FUNCTION public.invoice_goods_answers_check(p_workspace_id uuid, p_invoice_id uuid, p_goods jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  -- a credit note is answered in words of its own, so that an approval that waits says which question it answers
  v_note boolean := exists (select 1 from public.invoices i where i.id = p_invoice_id and i.workspace_id = p_workspace_id and i.credit_of_invoice_id is not null);
begin
  if p_goods is null then return; end if;
  if jsonb_typeof(p_goods) <> 'array'
     or exists (select 1 from jsonb_array_elements(p_goods) g
                 where jsonb_typeof(g) <> 'object' or coalesce(g ->> 'goods', '') <> all (case when v_note then array['here', 'gone'] else array['back', 'out'] end) or g ->> 'line_id' is null)
     or (select count(*) <> count(distinct g ->> 'line_id') from jsonb_array_elements(p_goods) g)
     or exists (select 1 from (select x.line_id from public.invoice_goods_out_lines(p_workspace_id, p_invoice_id) x where not v_note
                               union all select x.line_id from public.credit_note_goods_lines(p_workspace_id, p_invoice_id) x where v_note) o
                 where not exists (select 1 from jsonb_array_elements(p_goods) g where g ->> 'line_id' = o.line_id)) then
    raise exception 'say for each line whether its goods are back' using errcode = 'DKI04', detail = '{"reason": "goods_unanswered"}';
  end if;
end;
$function$;
revoke execute on function public.invoice_goods_answers_check(uuid, uuid, jsonb) from public, anon, authenticated;

-- restates 1504
create or replace FUNCTION public.void_invoice(p_invoice_id uuid, p_goods jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_invoice public.invoices;
  v_actor public.members;
  v_actor_name text;
begin
  select * into v_invoice from public.invoices where id = p_invoice_id;
  if v_invoice.id is null then
    -- an unknown invoice is answered by the same actor check a foreign one meets, word for word and code for code:
    -- the answer never tells whether an invoice exists (314)
    v_actor := public.issuing_member(null);
  end if;
  v_actor := public.issuing_member(v_invoice.workspace_id);
  -- the pair of an order shared with a linked business comes before everything else that is held
  perform public.interworkspace_hold_source(v_invoice.workspace_id, 'invoice', coalesce(v_invoice.credit_of_invoice_id, p_invoice_id));
  perform pg_advisory_xact_lock(hashtext(v_invoice.workspace_id::text));
  select * into v_invoice from public.invoices where id = p_invoice_id for update;
  if exists (select 1 from public.invoice_matches
              where invoice_id = p_invoice_id) then
    raise exception 'invoice is matched' using errcode = 'DKI04';
  end if;
  if v_invoice.settled_by_invoice_id is not null then
    raise exception 'invoice is settled' using errcode = 'DKI04', detail = '{"reason": "settled"}';
  end if;
  if v_invoice.voided_at is not null then
    raise exception 'invoice already voided' using errcode = 'DKI03', detail = '{"reason": "voided"}';
  end if;
  -- #4558: a credited invoice is corrected by its credit notes, never marked erroneous beside them. The invoice's row
  -- is taken first, as issuing a credit note takes it: a credit note issued meanwhile is seen once it is committed.
  perform 1 from public.invoices where id = p_invoice_id for update;
  if coalesce(public.deposit_deducted_by(p_invoice_id), public.credit_note_kept_by(v_invoice)) is not null then
    raise exception 'an invoice takes this deposit off' using errcode = 'DKI04', detail = jsonb_build_object('reason', 'deposit_deducted',
      'number', coalesce(public.deposit_deducted_by(p_invoice_id), public.credit_note_kept_by(v_invoice)))::text;
  end if;
  if exists (select 1 from public.invoices c
              where c.workspace_id = v_invoice.workspace_id and c.credit_of_invoice_id = p_invoice_id
                and c.voided_at is null) then
    raise exception 'invoice is credited' using errcode = 'DKI04', detail = '{"reason": "credited"}';
  end if;
  if v_invoice.credit_of_invoice_id is not null and p_goods is not null then
    -- the goods a credit note brought in: out again, or here and open on their delivery
    perform public.credit_note_goods_settle(v_invoice.workspace_id, v_actor.id, p_invoice_id, p_goods);
  else
    perform public.invoice_goods_answers_check(v_invoice.workspace_id, p_invoice_id, p_goods);
  end if;
  select coalesce(display_name, '') into v_actor_name
    from public.profiles where id = v_actor.user_id;
  update public.invoices
     set voided_at = now(), voided_by_name = v_actor_name
   where id = p_invoice_id;
  if v_invoice.kind = 'settlement' then
    update public.invoices set settled_by_invoice_id = null
      where settled_by_invoice_id = p_invoice_id;
  end if;
  -- the goods it sold come back to the place they left; where a person said which line's goods the customer keeps, those stay out
  perform public.invoice_goods_return(v_invoice.workspace_id, v_actor.id, p_invoice_id, case when p_goods is not null then
    array(select g ->> 'line_id' from jsonb_array_elements(p_goods) g where g ->> 'goods' = 'back') end);
  if v_invoice.credit_of_invoice_id is not null and p_goods is not null
     or exists (select 1 from public.stock_reversals r where r.workspace_id = v_invoice.workspace_id and r.goods_again
       and r.source_movement_id in (select o.movement_id
         from public.invoice_goods_out(v_invoice.workspace_id, coalesce(v_invoice.credit_of_invoice_id, p_invoice_id)) o)) then
    perform public.interworkspace_tell_source(v_invoice.workspace_id, 'invoice', coalesce(v_invoice.credit_of_invoice_id, p_invoice_id));
  end if;
end;
$function$;
revoke execute on function public.void_invoice(uuid, jsonb) from public, anon;
grant execute on function public.void_invoice(uuid, jsonb) to authenticated;

-- ── credited again, cancelled again ───────────────────────────────────────
-- restates 1486
create or replace FUNCTION public.goods_again_credit(p_workspace_id uuid, p_invoice_id uuid, p_credit_id uuid, p_line text, p_quantity numeric, p_credited numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_gone numeric;
  v_again numeric;
  v_due numeric;
  v_take numeric := 0;
  v_rest numeric;
  r record;
begin
  select sum(gl.quantity), coalesce(sum(public.goods_delivery_line_again(gl)), 0) into v_gone, v_again
    from public.goods_delivery_lines gl
   where gl.workspace_id = p_workspace_id and gl.id in (
     select gm.delivery_line_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
       join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = sm.movement_id
      where sm.invoice_line_id::text = p_line);
  if v_again = 0 then return '{"credited": 0, "again": 0}'; end if;
  -- open: as much of it as the line still misses at the customer
  v_rest := least(v_again, greatest(p_quantity - (v_gone - v_again), 0));
  v_due := v_gone - v_again + v_rest;
  if v_rest > 0 then
    -- what the credit notes reach, less what came back for good; of an item made of others, the part of which most came back decides
    select round(least(v_rest, greatest(min(least(p_credited / p_quantity, 1) * v_due - (c.back * v_gone / c.sold - v_again)), 0)), 6) into v_take
      from (select sum(m.quantity) as sold, sum((select coalesce(sum(b.quantity), 0)
                     from public.goods_movement_back(p_workspace_id, m.id) b)) as back
              from public.stock_movements m
             where m.workspace_id = p_workspace_id and m.id in (
               select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm where sm.invoice_line_id::text = p_line)
             group by m.item_id, m.variant_id) c;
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
  end if;
  return jsonb_build_object('credited', v_take, 'again', v_again - v_take, 'gone', v_gone, 'due', v_due);
end;
$function$;
revoke execute on function public.goods_again_credit(uuid, uuid, uuid, text, numeric, numeric) from public, anon, authenticated;

-- restates 1486: 8 of 145 lines change
create or replace FUNCTION public.invoice_credit_goods_return(p_workspace_id uuid, p_actor uuid, p_invoice_id uuid, p_credit_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_credit public.invoices;
  v_invoice public.invoices;
  v_tags boolean := public.feature_effective(p_workspace_id, 'stockTags');
  v_return uuid := md5('invoice_credit_return:' || p_credit_id::text)::uuid;
  v_lines jsonb := '[]'::jsonb;
  v_sources jsonb := '[]'::jsonb;
  v_moved jsonb;
  v_no integer := 0;
  c jsonb;
  m record;
  v_line text;
  v_qty numeric;
  v_credited numeric;
  v_sold numeric;
  v_reversed numeric;
  v_left numeric;
  v_take numeric;
  v_units jsonb;
  v_goods jsonb;
  v_told boolean := false;
  k record;
begin
  select * into v_credit from public.invoices where id = p_credit_id and workspace_id = p_workspace_id;
  select * into v_invoice from public.invoices where id = p_invoice_id and workspace_id = p_workspace_id;
  if v_credit.credit_goods ->> 'to' = 'customer'
     or not exists (select 1 from jsonb_array_elements(v_credit.lines) x where x ->> 'supply' = 'goods') then
    return 0;
  end if;
  -- the items, then the sales, each in id order: the order a return by the stock door and a void take them in
  perform 1 from public.services s
   where s.workspace_id = p_workspace_id
     and s.id in (select x.item_id from public.stock_movements x
                   where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_goods_out(p_workspace_id, p_invoice_id) sm))
   order by s.id for update;
  perform 1 from public.stock_movements x
   where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_goods_out(p_workspace_id, p_invoice_id) sm)
   order by x.id for update;
  for c in select e from jsonb_array_elements(v_credit.lines) e where e ->> 'supply' = 'goods' loop
    v_line := c #>> '{commercial,credits_line_id}';
    select (l #>> '{commercial,quantity}')::numeric into v_qty
      from jsonb_array_elements(v_invoice.lines) l where l #>> '{commercial,line_id}' = v_line;
    -- what the live credit notes of the invoice credited on this line, this one included
    select coalesce(sum((cl #>> '{commercial,quantity}')::numeric), 0) into v_credited
      from public.invoices ci, jsonb_array_elements(ci.lines) cl
     where ci.workspace_id = p_workspace_id and ci.credit_of_invoice_id = p_invoice_id and ci.voided_at is null
       and ci.credit_goods ->> 'to' is distinct from 'customer'
       and cl #>> '{commercial,credits_line_id}' = v_line;
    -- goods that came back to go again: the ones still open are taken off the order first, for they are at nobody's place but ours
    v_goods := public.goods_again_credit(p_workspace_id, p_invoice_id, p_credit_id, v_line, v_qty, v_credited);
    v_told := v_told or (v_goods ->> 'credited')::numeric > 0;
    -- each component of the line comes back by the same share: a plain item is its own only one
    for k in
      select x.item_id, x.variant_id, bool_or(x.composition_id is not null) as composed
        from public.stock_movements x
       where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
                 where sm.invoice_line_id::text = v_line)
       group by x.item_id, x.variant_id order by x.item_id, x.variant_id nulls first
    loop
    select coalesce(sum(x.quantity), 0),
           -- what came back and was not put back with the customer since
           coalesce(sum((select sum(b.quantity) from public.goods_movement_back(p_workspace_id, x.id) b)), 0)
      into v_sold, v_reversed
      from public.stock_movements x
     where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
                 where sm.invoice_line_id::text = v_line)
       and x.item_id = k.item_id and x.variant_id is not distinct from k.variant_id;
    if (v_goods ->> 'again')::numeric > 0 then
      -- goods that came back and were sent again count on neither side: neither as sold twice nor as brought back
      v_reversed := round(v_reversed - v_sold * (v_goods ->> 'again')::numeric / (v_goods ->> 'gone')::numeric, 6);
      v_sold := round(v_sold * (v_goods ->> 'due')::numeric / (v_goods ->> 'gone')::numeric, 6);
    end if;
    v_left := least(v_sold, case when k.composed then round(v_sold * v_credited / v_qty, 6) else v_sold * v_credited / v_qty end) - v_reversed;
    continue when v_left <= 0;
    for m in
      select x.*, x.quantity - coalesce((select sum(r.quantity) from public.stock_reversals r
                                          where r.workspace_id = p_workspace_id and r.source_movement_id = x.id), 0) as still_out
        from public.stock_movements x
       where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_goods_out(p_workspace_id, p_invoice_id) sm
                 where sm.invoice_line_id::text = v_line)
         and x.item_id = k.item_id and x.variant_id is not distinct from k.variant_id
       -- the sales first, then what a corrected return or a cancelled credit note put back with the customer
       order by x.reason <> 'sale', x.request_id, x.line_no, x.part
    loop
      exit when v_left <= 0;
      continue when m.still_out <= 0;
      v_take := least(m.still_out, v_left);
      v_units := null;
      if v_tags and exists (select 1 from public.stock_movement_units mu where mu.movement_id = m.id) then
        -- pieces come back whole: the ones of this sale still at the customer, in id order
        v_take := floor(v_take);
        continue when v_take <= 0;
        select jsonb_agg(jsonb_build_object('piece_id', u.unit_id) order by u.unit_id) into v_units
          from (select mu.unit_id from public.stock_movement_pieces_left(p_workspace_id, m.id) mu
                 order by mu.unit_id limit v_take::integer) u;
        continue when v_units is null;
        v_take := jsonb_array_length(v_units);
      end if;
      v_no := v_no + 1;
      v_lines := v_lines || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'item_id', m.item_id, 'variant_id', m.variant_id, 'lot_id', m.lot_id,
        'from', m.to_location_id, 'to', coalesce((v_credit.credit_goods ->> 'location_id')::uuid, m.from_location_id),
        'quantity', trim_scale(v_take)::text, 'line_no', v_no, 'expired_ack', true,
        'invoice_line_id', c #>> '{commercial,line_id}', 'units', v_units)));
      v_sources := v_sources || jsonb_build_array(jsonb_build_object(
        'line_no', v_no, 'source', m.id, 'quantity', trim_scale(v_take)::text));
      v_left := v_left - v_take;
    end loop;
    end loop;
  end loop;
  if v_told then
    perform public.interworkspace_tell_source(p_workspace_id, 'invoice', p_invoice_id);
  end if;
  if v_no = 0 then
    return 0;
  end if;
  perform set_config('deskilo.invoice_links', 'on', true);
  v_moved := public.stock_apply_lines(p_workspace_id, p_actor, v_return,
    v_lines, 'return_in', now(), jsonb_build_object('invoice_id', p_credit_id), 'return');
  perform set_config('deskilo.invoice_links', 'off', true);
  -- the credit note's return is recorded as the return it is, so the one bound counts it
  insert into public.stock_returns (workspace_id, return_id, kind, digest, request_id, actor_member_id, occurred_at, result)
  values (p_workspace_id, v_return, 'customer', md5('invoice_credit:' || p_credit_id::text), v_return, p_actor, now(),
          jsonb_build_object('return_id', v_return, 'kind', 'customer', 'invoice_id', p_credit_id,
                             'credit_of_invoice_id', p_invoice_id, 'lines', (
            select jsonb_agg(jsonb_build_object(
                     'return_line_id', md5('invoice_credit_return_line:' || p_credit_id::text || ':' || (s ->> 'source'))::uuid,
                     'movement_id', mv ->> 'id', 'source_movement_id', s ->> 'source', 'quantity', s ->> 'quantity')
                     order by (s ->> 'line_no')::int)
              from jsonb_array_elements(v_sources) s
              join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (s ->> 'line_no')::int)));
  insert into public.stock_reversals (workspace_id, return_id, return_line_id, kind, source_movement_id, movement_id, quantity)
  select p_workspace_id, v_return, md5('invoice_credit_return_line:' || p_credit_id::text || ':' || (s ->> 'source'))::uuid,
         'customer', (s ->> 'source')::uuid, (mv ->> 'id')::uuid, (s ->> 'quantity')::numeric
    from jsonb_array_elements(v_sources) s
    join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (s ->> 'line_no')::int;
  return v_no;
end
$function$;
revoke execute on function public.invoice_credit_goods_return(uuid, uuid, uuid, uuid) from public, anon, authenticated;

-- restates 1504
create or replace FUNCTION public.invoice_goods_return(p_workspace_id uuid, p_actor uuid, p_invoice_id uuid, p_lines text[] DEFAULT NULL::text[], p_return uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_lines jsonb;
  v_sources jsonb;
  v_moved jsonb;
  v_tags boolean := public.feature_effective(p_workspace_id, 'stockTags');
  v_return uuid := coalesce(p_return, md5('invoice_return:' || p_invoice_id::text)::uuid);
begin
  -- the items, then the sales, each in id order: the order a return by the stock door takes them in
  perform 1 from public.services s
   where s.workspace_id = p_workspace_id
     and s.id in (select x.item_id from public.stock_movements x
                   where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_goods_out(p_workspace_id, p_invoice_id) sm
     where p_lines is null and sm.sale or sm.invoice_line_id::text = any (p_lines)))
   order by s.id for update;
  perform 1 from public.stock_movements x
   where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_goods_out(p_workspace_id, p_invoice_id) sm
     where p_lines is null and sm.sale or sm.invoice_line_id::text = any (p_lines))
   order by x.id for update;
  -- what is still out on each sale: its quantity less what was reversed on it
  select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
           'item_id', m.item_id, 'variant_id', m.variant_id, 'lot_id', m.lot_id,
           'from', m.to_location_id, 'to', m.from_location_id,
           'quantity', trim_scale(m.still_out)::text, 'line_no', m.rn, 'expired_ack', true,
           'invoice_line_id', (select sm.invoice_line_id from public.invoice_goods_out(p_workspace_id, p_invoice_id) sm
                                where sm.movement_id = m.id),
           'units', case when v_tags then (select jsonb_agg(jsonb_build_object('piece_id', mu.unit_id) order by mu.unit_id)
                                              from public.stock_movement_pieces_left(p_workspace_id, m.id) mu) end))
           order by m.rn), '[]'::jsonb),
         coalesce(jsonb_agg(jsonb_build_object('line_no', m.rn, 'source', m.id, 'quantity', trim_scale(m.still_out)::text)
           order by m.rn), '[]'::jsonb)
    into v_lines, v_sources
    from (select y.*, row_number() over (order by y.request_id, y.line_no, y.part) rn
            from (select x.*, x.quantity - coalesce((select sum(r.quantity) from public.stock_reversals r
                                                       where r.workspace_id = p_workspace_id and r.source_movement_id = x.id), 0) as still_out
                    from public.stock_movements x
                   where x.workspace_id = p_workspace_id and x.id in (select sm.movement_id from public.invoice_goods_out(p_workspace_id, p_invoice_id) sm
     where p_lines is null and sm.sale or sm.invoice_line_id::text = any (p_lines))) y
           where y.still_out > 0) m;
  if jsonb_array_length(v_lines) = 0 then
    return 0;
  end if;
  perform set_config('deskilo.invoice_links', 'on', true);
  v_moved := public.stock_apply_lines(p_workspace_id, p_actor, v_return,
    v_lines, 'return_in', now(), jsonb_build_object('invoice_id', p_invoice_id), 'return');
  perform set_config('deskilo.invoice_links', 'off', true);
  -- the void is recorded as the return it is: one return, one reversal per sale, each naming the movement that brought it back
  insert into public.stock_returns (workspace_id, return_id, kind, digest, request_id, actor_member_id, occurred_at, result)
  values (p_workspace_id, v_return, 'customer', md5('invoice_void:' || v_return::text), v_return, p_actor, now(),
          jsonb_build_object('return_id', v_return, 'kind', 'customer', 'invoice_id', p_invoice_id, 'lines', (
            select jsonb_agg(jsonb_build_object(
                     'return_line_id', md5('invoice_return_line:' || (s ->> 'source'))::uuid, 'movement_id', mv ->> 'id',
                     'source_movement_id', s ->> 'source', 'quantity', s ->> 'quantity', 'remaining', '0')
                     order by (s ->> 'line_no')::int)
              from jsonb_array_elements(v_sources) s
              join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (s ->> 'line_no')::int)));
  insert into public.stock_reversals (workspace_id, return_id, return_line_id, kind, source_movement_id, movement_id, quantity)
  select p_workspace_id, v_return, md5('invoice_return_line:' || (s ->> 'source'))::uuid, 'customer',
         (s ->> 'source')::uuid, (mv ->> 'id')::uuid, (s ->> 'quantity')::numeric
    from jsonb_array_elements(v_sources) s
    join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = (s ->> 'line_no')::int;
  return jsonb_array_length(v_lines);
end
$function$;
revoke execute on function public.invoice_goods_return(uuid, uuid, uuid, text[], uuid) from public, anon, authenticated;

-- restates 1504
create or replace FUNCTION public.invoice_goods_again(p_workspace_id uuid, p_actor uuid, p_invoice_id uuid)
 RETURNS text[]
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_of uuid;
  v_member uuid;
  v_done text[] := array[]::text[];
  v_idx integer := 0;
  l jsonb;
  v_line text;
  o record;
  v_parts jsonb;
  v_moved jsonb;
  v_delivery uuid;
  v_dl uuid;
  v_since timestamptz;
begin
  select d.goods_of_invoice_id, d.subject_member_id into v_of, v_member from public.standalone_invoice_drafts d
   where d.workspace_id = p_workspace_id and d.issued_invoice_id = p_invoice_id;
  if v_of is null then return v_done; end if;
  perform 1 from public.invoices i where i.id = v_of and i.workspace_id = p_workspace_id for update;
  perform public.sold_items_lock(p_workspace_id, (
    select jsonb_agg(jsonb_build_object('item_id', x #>> '{stock,item_id}', 'variant_id', x #>> '{stock,variant_id}'))
      from public.invoices i, jsonb_array_elements(i.lines) x where i.id = p_invoice_id and x ->> 'supply' = 'goods'), public.workspace_today(p_workspace_id));
  for l in select e from public.invoices i, jsonb_array_elements(i.lines) with ordinality x (e, n) where i.id = p_invoice_id order by x.n loop
    v_idx := v_idx + 1;
    v_line := l #>> '{commercial,line_id}';
    continue when l ->> 'supply' is distinct from 'goods'
      or not exists (select 1 from public.invoice_goods_out(p_workspace_id, v_of) g where g.invoice_line_id::text = v_line);
    select * into o from public.invoice_goods_out_lines(p_workspace_id, v_of) x where x.line_id = v_line;
    if o.line_id is null or o.quantity <> (l #>> '{commercial,quantity}')::numeric
       or (o.line #>> '{stock,item_id}') is distinct from (l #>> '{stock,item_id}')
       or (o.line #>> '{stock,variant_id}') is distinct from (l #>> '{stock,variant_id}')
       or (o.line #> '{commercial,unit,code}') is distinct from (l #> '{commercial,unit,code}')
       or not exists (select 1 from public.invoices i where i.id = v_of and i.member_id = v_member and i.voided_at is not null) then
      raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_goods_out';
    end if;
    select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('item_id', m.item_id, 'variant_id', m.variant_id, 'lot_id', m.lot_id,
             'composition_id', m.composition_id, 'from', m.from_location_id, 'to', m.to_location_id, 'quantity', trim_scale(g.still_out)::text,
             'invoice_line_id', v_line, 'expired_ack', true,
             'units', (select jsonb_agg(jsonb_build_object('piece_id', mu.unit_id) order by mu.unit_id)
                         from public.stock_movement_pieces_left(p_workspace_id, m.id) mu))) order by m.id), min(m.occurred_at)
      into v_parts, v_since
      from public.invoice_goods_out(p_workspace_id, v_of) g join public.stock_movements m on m.workspace_id = p_workspace_id and m.id = g.movement_id
     where g.invoice_line_id::text = v_line and g.still_out > 0;
    perform public.invoice_goods_return(p_workspace_id, p_actor, v_of, array[v_line],
      md5('invoice_goods_again:' || p_invoice_id::text || ':' || v_line)::uuid);
    perform set_config('deskilo.invoice_links', 'on', true);
    v_moved := public.stock_apply_lines(p_workspace_id, p_actor, md5('invoice_goods_again_sale:' || p_invoice_id::text || ':' || v_line)::uuid,
      v_parts, 'sale', now(), jsonb_build_object('invoice_id', p_invoice_id), 'generic');
    perform set_config('deskilo.invoice_links', 'off', true);
    if public.feature_effective(p_workspace_id, 'goodsDelivery') then
      -- where goods are delivered on their own, the new invoice is delivered on the day they left
      if v_delivery is null then
        insert into public.goods_deliveries (workspace_id, source_kind, source_id, request_id, delivered_by_member_id, delivered_on)
        values (p_workspace_id, 'invoice', p_invoice_id, md5('invoice_goods_again:' || p_invoice_id::text)::uuid, p_actor,
                (v_since at time zone (select w.timezone from public.workspaces w where w.id = p_workspace_id))::date)
        returning id into v_delivery;
      end if;
      insert into public.goods_delivery_lines (workspace_id, delivery_id, line_id, quantity)
      values (p_workspace_id, v_delivery, v_line::uuid, o.quantity) returning id into v_dl;
      insert into public.goods_delivery_movements (workspace_id, delivery_line_id, movement_id)
      select p_workspace_id, v_dl, (mv ->> 'id')::uuid from jsonb_array_elements(v_moved) mv;
    end if;
    v_done := v_done || v_line;
  end loop;
  return v_done;
end;
$function$;
revoke execute on function public.invoice_goods_again(uuid, uuid, uuid) from public, anon, authenticated;

-- ── the story of an order ─────────────────────────────────────────────────
-- restates 1338
create or replace FUNCTION public.customer_order_events(o customer_orders)
 RETURNS TABLE(kind text, at timestamp with time zone, rank integer, id uuid, member_id uuid, revision integer, reason text, delivery_id uuid, invoice_id uuid, invoice_number text)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with opened as materialized (
    select e.id, e.created_at as at, e.actor_member_id as member_id, (e.payload ->> 'invoice_id')::uuid as invoice_id, e.payload ->> 'number' as invoice_number,
           (x.closing ->> 'at')::timestamptz as closed_at, (x.closing ->> 'by')::uuid as closed_by,
           (x.closing ->> 'revision')::integer as revision, x.closing ->> 'reason' as reason
      -- the event is written with the cancellation of a credit note of this order, at the same moment: found by its time
      from public.customer_order_invoicings v
      join public.invoices c on c.workspace_id = o.workspace_id and c.credit_of_invoice_id = v.invoice_id and c.voided_at is not null
      join public.events e on e.workspace_id = o.workspace_id and e.created_at = c.voided_at and e.type = 'invoice_void'
     cross join lateral (select e.payload -> 'order_opened_again' as closing) x
     where v.order_id = o.id and x.closing ->> 'order_id' = o.id::text
  )
  -- the creation and an amendment are stamped with the account that wrote the row: its member here
  select 'created', o.created_datetime, 0, o.id,
         (select m.id from public.members m
           where m.workspace_id = o.workspace_id and m.user_id = o.created_by_user limit 1),
         1, null::text, null::uuid, null::uuid, null::text
  union all
  select 'amended', r.created_datetime, 2 * r.revision - 1, r.id,
         (select m.id from public.members m
           where m.workspace_id = o.workspace_id and m.user_id = r.created_by_user limit 1),
         r.revision, null, null, null, null
    from public.customer_order_revisions r where r.order_id = o.id and r.revision > 1
     -- the revision a closed rest wrote is told as the closing
     and r.revision is distinct from o.closed_revision and not exists (select 1 from opened where opened.revision = r.revision)
  union all
  select 'confirmed', r.confirmed_at, 2 * r.revision, r.id, r.confirmed_by_member_id, r.revision, null, null, null, null
    from public.customer_order_revisions r where r.order_id = o.id and r.status = 'confirmed'
     and r.revision is distinct from o.closed_revision and not exists (select 1 from opened where opened.revision = r.revision)
  union all
  select 'delivered', d.delivered_at, 1000000, d.id, d.delivered_by_member_id, null, null, d.id, null, null
    from public.goods_deliveries d
   where d.workspace_id = o.workspace_id and d.source_kind = 'order' and d.source_id = o.id
  union all
  -- the newest word on who carries a delivery and its code
  select 'tracked', d.tracked_at, 1000001, d.id, d.tracked_by_member_id, null, null, d.id, null, null
    from public.goods_deliveries d
   where d.workspace_id = o.workspace_id and d.source_kind = 'order' and d.source_id = o.id and d.tracked_at is not null
  union all
  select 'invoiced', i.invoiced_at, 2000000, i.invoice_id, i.invoiced_by_member_id, null, null, null, i.invoice_id, v.number
    from public.customer_order_invoicings i join public.invoices v on v.id = i.invoice_id
   where i.order_id = o.id
  union all
  select 'closed', o.closed_at, 1500000, o.id, o.closed_by_member_id, o.closed_revision, o.close_reason, null, null, null
   where o.closed_at is not null
  union all
  -- a rest that was closed and is open again: both are told, the closing with its reason
  select 'closed', w.closed_at, 1500000, w.id, w.closed_by, w.revision, w.reason, null, null, null from opened w
  union all
  select 'reopened', w.at, 1500001, w.id, w.member_id, w.revision, null, null, w.invoice_id, w.invoice_number from opened w
  union all
  select 'cancelled', o.cancelled_at, 3000000, o.id, o.cancelled_by_member_id, null, o.cancel_reason, null, null, null
   where o.cancelled_at is not null;
$function$;
revoke execute on function public.customer_order_events(customer_orders) from public, anon;

select public.set_deskilo_schema_version(1507);
