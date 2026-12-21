-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_return_check(p_workspace_id uuid, p_order customer_orders, p_lines jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_src public.customer_orders;
  v_line record;
begin
  -- the order returned is the lock: two return orders of one order are checked one after the other, so together they
  -- never take back more than was delivered
  select * into v_src from public.customer_orders o
   where o.id = p_order.returns_order_id and o.workspace_id = p_workspace_id for update;
  if v_src.id is null or v_src.id = p_order.id or v_src.order_type = 'return'
     or v_src.status not in ('confirmed', 'invoiced') or v_src.subject_member_id <> p_order.subject_member_id then
    raise exception 'a return order names a confirmed or invoiced order of the same customer'
      using errcode = 'DKQ06', detail = 'returns_order_id';
  end if;
  for v_line in
    with mine as (
      -- a line taken back twice in one order counts once, at its first place
      select e ->> 'line_id' as line_id, sum((e ->> 'quantity')::numeric) as quantity, min(x.pos) as pos
        from jsonb_array_elements(p_lines) with ordinality x(e, pos)
       group by e ->> 'line_id'),
    in_force as (
      select e ->> 'line_id' as line_id
        from public.customer_order_revisions r
       cross join lateral jsonb_array_elements(r.lines) e
       where r.order_id = v_src.id and r.status = 'confirmed' and r.superseded_at is null),
    -- what the other return orders still hold: the newest revision of each, an open amendment included, so a change
    -- not confirmed yet holds its quantities too; a cancelled one holds nothing
    elsewhere as (
      select e ->> 'line_id' as line_id, sum((e ->> 'quantity')::numeric) as quantity
        from public.customer_orders o
       cross join lateral (select r.lines from public.customer_order_revisions r
                            where r.order_id = o.id order by r.revision desc limit 1) newest
       cross join lateral jsonb_array_elements(newest.lines) e
       where o.workspace_id = p_workspace_id and o.returns_order_id = v_src.id and o.id <> p_order.id
         and o.status <> 'cancelled'
       group by e ->> 'line_id')
    select m.pos, m.quantity,
           exists (select 1 from in_force f where f.line_id = m.line_id) as on_order,
           coalesce((select g.delivered from public.goods_delivered(p_workspace_id, 'order', v_src.id) g
                      where g.line_id::text = m.line_id), 0)
             - coalesce((select w.quantity from elsewhere w where w.line_id = m.line_id), 0) as left_to_return
      from mine m
     order by m.pos
  loop
    if not v_line.on_order then
      raise exception 'a return takes back only lines of the order returned'
        using errcode = 'DKQ12', detail = 'line_' || v_line.pos || '_line_id';
    end if;
    if v_line.quantity > v_line.left_to_return then
      raise exception 'a return takes back no more than was delivered and not returned yet'
        using errcode = 'DKQ12', detail = 'line_' || v_line.pos || '_quantity';
    end if;
  end loop;
end;
$function$
