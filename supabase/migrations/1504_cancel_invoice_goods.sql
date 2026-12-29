-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one column, three new functions for apps, a defaulted answer on two; a customer return may follow a corrected return)
-- An app of the last release sends no answer when it cancels an invoice: the goods come back as before.
--
-- Cancelling an invoice says where its goods are. What the customer keeps stays out, is listed, and is received back or invoiced again.

-- ── what is out ───────────────────────────────────────────────────────────
-- Every movement that brought goods of an invoice to its customer, with what of it is still there: the sales, and the movements
-- by which a corrected return put goods back with the customer. Each is bound by its own quantity, so nothing is counted twice.
create or replace function public.invoice_goods_out(p_workspace_id uuid, p_invoice_id uuid)
returns table (movement_id uuid, invoice_line_id uuid, sale boolean, still_out numeric)
language sql stable security definer set search_path to '' as $function$
  with recursive went as (
    select sm.movement_id, sm.invoice_line_id, true as sale from public.invoice_sale_movements(p_workspace_id, p_invoice_id) sm
    union
    select c.movement_id, w.invoice_line_id, false
      from went w
      join public.stock_reversals r on r.workspace_id = p_workspace_id and r.source_movement_id = w.movement_id
      join public.stock_reversals c on c.workspace_id = p_workspace_id and c.source_movement_id = r.movement_id and c.kind = 'correction'
  )
  select w.movement_id, w.invoice_line_id, w.sale,
         m.quantity - coalesce((select sum(b.quantity) from public.stock_reversals b
                                 where b.workspace_id = p_workspace_id and b.source_movement_id = w.movement_id), 0)
    from went w join public.stock_movements m on m.workspace_id = p_workspace_id and m.id = w.movement_id;
$function$;
revoke execute on function public.invoice_goods_out(uuid, uuid) from public, anon, authenticated;

-- The lines of an invoice whose goods are with the customer, each in the unit of the line: of an item made of others the part
-- of which least is out decides.
create or replace function public.invoice_goods_out_lines(p_workspace_id uuid, p_invoice_id uuid)
returns table (line_id text, line jsonb, quantity numeric)
language sql stable security definer set search_path to '' as $function$
  select l.e #>> '{commercial,line_id}', l.e, round(coalesce(d.quantity, (l.e #>> '{commercial,quantity}')::numeric) * p.share, 6)
    from public.invoices i
   cross join lateral jsonb_array_elements(i.lines) l (e)
   cross join lateral (
     select min(x.still / x.sold) as share, max(x.still) as most
       from (select sum(o.still_out) as still, sum(m.quantity) filter (where o.sale) as sold
               from public.invoice_goods_out(p_workspace_id, p_invoice_id) o
               join public.stock_movements m on m.workspace_id = p_workspace_id and m.id = o.movement_id
              where o.invoice_line_id::text = l.e #>> '{commercial,line_id}'
              group by m.item_id, m.variant_id) x) p
    -- on deliveries of their own, only what was delivered of the line has left
   cross join lateral (
     select sum(gl.quantity) as quantity from public.goods_delivery_lines gl
      where gl.workspace_id = p_workspace_id and gl.id in (
        select gm.delivery_line_id from public.invoice_goods_out(p_workspace_id, p_invoice_id) o
          join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = o.movement_id
         where o.sale and o.invoice_line_id::text = l.e #>> '{commercial,line_id}')) d
   where i.id = p_invoice_id and i.workspace_id = p_workspace_id and l.e ->> 'supply' = 'goods' and p.most > 0;
$function$;
revoke execute on function public.invoice_goods_out_lines(uuid, uuid) from public, anon, authenticated;

-- An answer about the goods names every line that is out, once, as back or out. No answer at all is an app of before: it passes.
create or replace function public.invoice_goods_answers_check(p_workspace_id uuid, p_invoice_id uuid, p_goods jsonb)
returns void language plpgsql stable security definer set search_path to '' as $function$
begin
  if p_goods is null then return; end if;
  if jsonb_typeof(p_goods) <> 'array'
     or exists (select 1 from jsonb_array_elements(p_goods) g
                 where jsonb_typeof(g) <> 'object' or coalesce(g ->> 'goods', '') not in ('back', 'out') or g ->> 'line_id' is null)
     or (select count(*) <> count(distinct g ->> 'line_id') from jsonb_array_elements(p_goods) g)
     or exists (select 1 from public.invoice_goods_out_lines(p_workspace_id, p_invoice_id) o
                 where not exists (select 1 from jsonb_array_elements(p_goods) g where g ->> 'line_id' = o.line_id)) then
    raise exception 'say for each line whether its goods are back' using errcode = 'DKI04', detail = '{"reason": "goods_unanswered"}';
  end if;
end;
$function$;
revoke execute on function public.invoice_goods_answers_check(uuid, uuid, jsonb) from public, anon, authenticated;

-- ── invoiced again ─────────────────────────────────────────────────────────
alter table public.standalone_invoice_drafts add column goods_of_invoice_id uuid,
  add constraint standalone_invoice_drafts_goods_of foreign key (workspace_id, goods_of_invoice_id) references public.invoices (workspace_id, id) on delete restrict;
-- audience: all row readers (whoever may read the draft: the people who issue and who read the finances)
comment on column public.standalone_invoice_drafts.goods_of_invoice_id is
  'The cancelled invoice whose goods the customer kept and this draft invoices again; its lines keep their line ids.';
create index standalone_invoice_drafts_goods_of_idx on public.standalone_invoice_drafts (goods_of_invoice_id) where goods_of_invoice_id is not null;

-- The lines of a new invoice whose goods the customer kept from the cancelled one: they come back to the place they left and
-- leave it again for the new invoice in the same moment, the same lots and pieces, so no shelf changes and everything that
-- follows an invoice's own sales (a credit note, a further cancellation, the trace) finds them. Answers the line ids it did.
create or replace function public.invoice_goods_again(p_workspace_id uuid, p_actor uuid, p_invoice_id uuid)
returns text[] language plpgsql security definer set search_path to 'public' as $function$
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
             'units', (select jsonb_agg(jsonb_build_object('piece_id', mu.unit_id) order by mu.unit_id) from public.stock_movement_units mu
                         join public.stock_tagged_units tu on tu.workspace_id = p_workspace_id and tu.id = mu.unit_id
                        where mu.movement_id = m.id and tu.location_id = m.to_location_id))) order by m.id), min(m.occurred_at)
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

-- The draft that invoices again what the customer kept from a cancelled invoice, as its lines were written; the open one if
-- there is one.
create or replace function public.draft_goods_again_v1(p_workspace_id uuid, p_invoice_id uuid)
returns uuid language plpgsql security definer set search_path to '' as $function$
declare
  v_actor public.members;
  v_old public.invoices;
  v_id uuid;
begin
  v_actor := public.issuing_member(p_workspace_id);
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into v_old from public.invoices i where i.id = p_invoice_id and i.workspace_id = p_workspace_id and i.voided_at is not null for update;
  if v_old.id is null or not exists (select 1 from public.invoice_goods_out_lines(p_workspace_id, p_invoice_id)) then
    raise exception 'no goods of this invoice are with the customer' using errcode = 'DKI04', detail = '{"reason": "goods_not_out"}';
  end if;
  select d.id into v_id from public.standalone_invoice_drafts d
   where d.workspace_id = p_workspace_id and d.goods_of_invoice_id = p_invoice_id and d.status = 'draft' limit 1;
  if v_id is not null then return v_id; end if;
  insert into public.standalone_invoice_drafts (workspace_id, subject_member_id, service_date, due_on, buyer_reference, purchase_order,
                                                lines, goods_of_invoice_id)
  select p_workspace_id, d.subject_member_id, public.workspace_today(p_workspace_id),
         public.workspace_today(p_workspace_id) + greatest(d.due_on - d.service_date, 0), d.buyer_reference, d.purchase_order,
         (select jsonb_agg((case when o.quantity = (e ->> 'quantity')::numeric then e else e - 'units' end)
                           || jsonb_build_object('quantity', trim_scale(o.quantity)::text) order by n)
            from jsonb_array_elements(d.lines) with ordinality x (e, n)
            join public.invoice_goods_out_lines(p_workspace_id, p_invoice_id) o on o.line_id = e ->> 'line_id'), p_invoice_id
    from public.standalone_invoice_drafts d where d.workspace_id = p_workspace_id and d.issued_invoice_id = p_invoice_id
  returning id into v_id;
  return v_id;
end;
$function$;
revoke execute on function public.draft_goods_again_v1(uuid, uuid) from public, anon;
grant execute on function public.draft_goods_again_v1(uuid, uuid) to authenticated;

-- What is with a customer: of one invoice, for the question of its cancellation; or, for a person, of every cancelled invoice:
-- delivered, not invoiced.
create or replace function public.goods_with_customer_v1(p_workspace_id uuid, p_member_id uuid default null, p_invoice_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path to '' as $function$
begin
  perform public.command_actor(p_workspace_id,
    case when public.has_permission(p_workspace_id, 'issueInvoices') then 'issueInvoices' else 'viewFinances' end,
    null, 'not allowed to read the goods with a customer', null, null);
  return coalesce((select jsonb_agg(jsonb_build_object('invoice_id', i.id, 'number', i.number, 'line_id', o.line_id,
             'name', coalesce(s.name, o.line ->> 'description', ''), 'quantity', trim_scale(o.quantity)::text,
             'unit', coalesce(o.line #>> '{commercial,unit,label}', ''), 'on_delivery', g.on_delivery, 'since', g.since,
             'movements', g.movements) order by i.issued_at, i.id, o.line_id)
      from public.invoices i
     cross join lateral public.invoice_goods_out_lines(p_workspace_id, i.id) o
      left join public.services s on s.workspace_id = p_workspace_id and s.id = (o.line #>> '{stock,item_id}')::uuid
     cross join lateral (
       select bool_or(exists (select 1 from public.goods_delivery_movements gm where gm.workspace_id = p_workspace_id and gm.movement_id = x.movement_id)) as on_delivery,
              min(m.occurred_at) as since,
              jsonb_agg(jsonb_build_object('movement_id', x.movement_id, 'quantity', trim_scale(x.still_out)::text) order by x.movement_id)
                filter (where x.still_out > 0) as movements
         from public.invoice_goods_out(p_workspace_id, i.id) x
         join public.stock_movements m on m.workspace_id = p_workspace_id and m.id = x.movement_id
        where x.invoice_line_id::text = o.line_id) g
     where i.workspace_id = p_workspace_id and i.credit_of_invoice_id is null
       and (i.id = p_invoice_id or p_invoice_id is null and i.member_id = p_member_id and i.voided_at is not null)), '[]');
end;
$function$;
revoke execute on function public.goods_with_customer_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.goods_with_customer_v1(uuid, uuid, uuid) to authenticated;

-- ── the functions that change ─────────────────────────────────────────────
drop function if exists public.invoice_goods_return(uuid, uuid, uuid);
drop function if exists public.void_invoice(uuid);
drop function if exists public.request_invoice_void(uuid, text);
drop function if exists public.request_invoice_void_v1(uuid, uuid, text);

-- restates 0975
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
                                              from public.stock_movement_units mu
                                              join public.stock_tagged_units tu on tu.workspace_id = p_workspace_id and tu.id = mu.unit_id
                                             where mu.movement_id = m.id and tu.location_id = m.to_location_id) end))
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

-- restates 1442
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
  perform public.invoice_goods_answers_check(v_invoice.workspace_id, p_invoice_id, p_goods);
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
  if exists (select 1 from public.stock_reversals r where r.workspace_id = v_invoice.workspace_id and r.goods_again
       and r.source_movement_id in (select sm.movement_id
         from public.invoice_sale_movements(v_invoice.workspace_id, coalesce(v_invoice.credit_of_invoice_id, p_invoice_id)) sm)) then
    perform public.interworkspace_tell_source(v_invoice.workspace_id, 'invoice', coalesce(v_invoice.credit_of_invoice_id, p_invoice_id));
  end if;
end;
$function$;
revoke execute on function public.void_invoice(uuid, jsonb) from public, anon;
grant execute on function public.void_invoice(uuid, jsonb) to authenticated;

-- restates 0181
create or replace FUNCTION public.request_invoice_void(p_invoice_id uuid, p_reason text DEFAULT ''::text, p_goods jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_inv public.invoices; v_actor public.members; v_id uuid; v_payload jsonb;
begin
  select * into v_inv from public.invoices where id = p_invoice_id;
  if v_inv.id is null then raise exception 'unknown invoice' using errcode = 'DKB02'; end if;
  v_actor := public.my_active_member(v_inv.workspace_id);
  if not public.has_permission(v_inv.workspace_id, 'issueInvoices') then raise exception 'not allowed to void invoices' using errcode = 'DKN01'; end if;
  perform public.invoice_goods_answers_check(v_inv.workspace_id, p_invoice_id, p_goods);
  v_payload := jsonb_build_object('invoice_id', p_invoice_id, 'number', v_inv.number, 'amount_cents', abs(v_inv.total_cents), 'reason', left(coalesce(p_reason, ''), 300))
    || case when p_goods is null then '{}'::jsonb else jsonb_build_object('goods', p_goods) end;
  if public.validation_requires(v_inv.workspace_id, 'invoice_void', abs(v_inv.total_cents)) then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (v_inv.workspace_id, 'invoice_void', 'submitted', v_actor.id, v_inv.member_id, v_payload, 'pending') returning id into v_id;
    return jsonb_build_object('pending', true, 'event_id', v_id);
  end if;
  perform public.void_invoice(p_invoice_id, p_goods);
  perform public.record_applied_event(v_inv.workspace_id, 'invoice_void', v_actor.id, v_inv.member_id, v_payload);
  return jsonb_build_object('pending', false);
end $function$;
revoke execute on function public.request_invoice_void(uuid, text, jsonb) from public, anon;
grant execute on function public.request_invoice_void(uuid, text, jsonb) to authenticated;

-- restates 0463
create or replace FUNCTION public.request_invoice_void_v1(p_invoice_id uuid, p_request_id uuid, p_reason text DEFAULT ''::text, p_goods jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.financial_subject_command_v1('invoice_void', p_invoice_id, p_request_id, p_reason, p_goods);
$function$;
revoke execute on function public.request_invoice_void_v1(uuid, uuid, text, jsonb) from public, anon;
grant execute on function public.request_invoice_void_v1(uuid, uuid, text, jsonb) to authenticated;

-- restates 0463
create or replace FUNCTION public.financial_subject_command_v1(p_kind text, p_invoice_id uuid, p_request_id uuid, p_text text, p_part jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv public.invoices;
  v_actor public.members;
  v_digest text;
  v_old public.financial_command_receipts;
  v_res jsonb;
begin
  select * into v_inv from public.invoices where id = p_invoice_id;
  if v_inv.id is null then raise exception 'unknown invoice' using errcode = 'DKB02'; end if;
  v_actor := public.my_active_member(v_inv.workspace_id);
  if not public.has_permission(v_inv.workspace_id, 'issueInvoices') then
    raise exception 'not allowed to issue invoices' using errcode = 'DKN01';
  end if;
  if p_request_id is null then raise exception 'a request id is required' using errcode = 'DKB02'; end if;
  v_digest := encode(sha256(convert_to((jsonb_build_object(
    'kind', p_kind, 'invoice_id', p_invoice_id, 'text', coalesce(p_text, '')
  ) || case when p_part is null then '{}'::jsonb else jsonb_build_object('part', p_part) end)::text, 'UTF8')), 'hex');

  perform pg_advisory_xact_lock(hashtextextended(
    'financial_command:' || v_inv.workspace_id::text || ':' || v_actor.id::text
      || ':' || p_request_id::text, 0));
  select * into v_old from public.financial_command_receipts r
   where r.workspace_id = v_inv.workspace_id
     and r.actor_member_id = v_actor.id and r.request_id = p_request_id;
  if found then
    if v_old.command_kind <> p_kind or v_old.payload_digest <> v_digest then
      raise exception 'request conflict: this request id was used for another command' using errcode = 'DKG30';
    end if;
    if v_old.state = 'applied' then
      return jsonb_build_object('pending', false, 'replayed', true);
    end if;
    return jsonb_build_object('pending', true, 'event_id', v_old.event_id, 'replayed', true);
  end if;

  if p_kind = 'invoice_void' then
    v_res := public.request_invoice_void(p_invoice_id, coalesce(p_text, ''), p_part);
  else
    v_res := public.request_refund(p_invoice_id, coalesce(p_text, ''), (p_part ->> 'amount_cents')::integer,
      (p_part ->> 'day')::date, p_part ->> 'way');
  end if;
  insert into public.financial_command_receipts
    (workspace_id, actor_member_id, request_id, command_kind, payload_digest, state,
     event_id, subject_invoice_id)
  values (v_inv.workspace_id, v_actor.id, p_request_id, p_kind, v_digest,
    case when (v_res->>'pending')::boolean then 'pending' else 'applied' end,
    case when (v_res->>'pending')::boolean then (v_res->>'event_id')::uuid end,
    p_invoice_id);
  return v_res;
end;
$function$;
revoke execute on function public.financial_subject_command_v1(text, uuid, uuid, text, jsonb) from public, anon, authenticated;

-- restates 1299
create or replace FUNCTION public.apply_validated_decision_0181()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_inv uuid; v_perms text[]; v_term jsonb;
begin
  if new.status = old.status or new.status <> 'confirmed' then return new; end if;
  case new.type
    when 'invoice_issue' then
      perform set_config('deskilo.invoice_approved', '1', true);
      v_inv := public.create_invoice(new.workspace_id, (new.payload->>'member_id')::uuid, new.payload->>'period', null,
        coalesce((new.payload->>'detailed')::boolean, false), coalesce(new.payload->>'kind', 'full'),
        coalesce((new.payload->>'allow_zero')::boolean, false), new.payload->>'buyer_reference', new.payload->>'purchase_order');
      perform set_config('deskilo.invoice_approved', '', true);
      update public.events set payload = payload || jsonb_build_object('invoice_id', v_inv) where id = new.id;
    when 'invoice_void' then perform public.void_invoice((new.payload->>'invoice_id')::uuid, new.payload->'goods');
    when 'refund' then
      -- the check locks the credit note, so the sum before and the sum after differ by this payout alone
      perform public.credit_note_refund_check((new.payload->>'invoice_id')::uuid, (new.payload->>'part_cents')::integer,
        (new.payload->>'day')::date, new.payload->>'way');
      v_term := to_jsonb(coalesce((select sum(r.amount_cents) from public.credit_note_refunds r
                                    where r.invoice_id = (new.payload->>'invoice_id')::uuid), 0));
      perform public.credit_note_refund_pay((new.payload->>'invoice_id')::uuid, coalesce(new.payload->>'note', ''),
        (new.payload->>'part_cents')::integer, (new.payload->>'day')::date, new.payload->>'way');
      if exists (select 1 from public.credit_note_refunds m
                  where m.invoice_id = (new.payload->>'invoice_id')::uuid
                    having sum(m.amount_cents) - v_term::text::bigint > (new.payload->>'amount_cents')::bigint) then
        raise exception 'more is to be paid back now than was approved' using errcode = 'DK409';
      end if;
    when 'member_status_change' then
      -- #3858: a scheduled change is the store's to apply
      if not (new.payload ? 'change_id') then
        -- #4008: a member who left comes back as a new member
        if new.payload->>'after' = 'active' then
          perform public.member_return_as_new((new.payload->>'member_id')::uuid);
        end if;
        update public.members set status = new.payload->>'after' where id = (new.payload->>'member_id')::uuid;
      end if;
    when 'subscription_change' then
      if not (new.payload ? 'change_id') then
        v_term := public.member_share_at_once((new.payload->>'member_id')::uuid,
          (new.payload->>'after')::int, new.actor_member_id, new.id);
        update public.events set payload = payload || jsonb_build_object('effective_on', v_term -> 'effective_on')
         where id = new.id;
      end if;
    when 'matrix_change' then
      if new.payload ? 'permission' then
        perform public.apply_role_permission_delta(new.workspace_id, new.payload->>'role',
                  new.payload->>'permission', (new.payload->>'enabled')::boolean);
      else
        select array_agg(x) into v_perms from jsonb_array_elements_text(new.payload->'after') x;
        update public.workspaces set role_permissions = jsonb_set(coalesce(role_permissions, '{}'::jsonb), array[new.payload->>'role'], coalesce(to_jsonb(v_perms), '[]'::jsonb)) where id = new.workspace_id;
      end if;
    else null;
  end case;
  return new;
end $function$;
revoke execute on function public.apply_validated_decision_0181() from public, anon;

-- restates 0867: 3 of 185 lines change
create or replace FUNCTION public.stock_return_v1(p_workspace_id uuid, p_request_id uuid, p_return_id uuid, p_kind text, p_lines jsonb, p_occurred_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.stock_ops_actor(p_workspace_id);
  v_at timestamptz := coalesce(p_occurred_at, now());
  e jsonb;
  v_no int := 0;
  v_digest text;
  v_done jsonb;
  v_first public.stock_returns;
  v_sources uuid[] := array[]::uuid[];
  v_lines uuid[] := array[]::uuid[];
  v_items uuid[];
  v_src public.stock_movements;
  v_unit text;
  v_qty numeric;
  v_prior numeric;
  v_loc public.stock_locations;
  v_line uuid;
  v_from uuid;
  v_to uuid;
  v_reason text;
  v_root text;
  v_links jsonb;
  v_mid uuid;
  v_transit uuid := public.stock_transit_place(p_workspace_id);
  v_out jsonb := '[]'::jsonb;
  v_rows jsonb := '[]'::jsonb;
  v_result jsonb;
begin
  if not public.feature_effective(p_workspace_id, 'stockReturns') then
    raise exception 'returns are off in this business' using errcode = 'DKG01';
  end if;
  perform public.stock_command_args(p_request_id, p_lines);
  if p_return_id is null or p_kind is null or p_kind not in ('customer', 'supplier', 'correction') then
    raise exception 'a return has an identity and a kind: customer, supplier or correction' using errcode = 'DKG07';
  end if;
  if v_at > now() + make_interval(mins => 5) then raise exception 'a command is not in the future' using errcode = 'DKG07'; end if;

  -- every line is well formed before anything is read or locked
  for e in select value from jsonb_array_elements(p_lines) loop
    v_no := v_no + 1;
    if coalesce(e ->> 'return_line_id', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
       or coalesce(e ->> 'source_movement_id', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
      raise exception 'line %: a line names its own id and the movement it reverses', v_no using errcode = 'DKG07';
    end if;
    if coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' or (e ->> 'quantity')::numeric <= 0 then
      raise exception 'line %: a quantity above zero', v_no using errcode = 'DKG07';
    end if;
    if p_kind <> 'correction' and coalesce(e ->> 'location', '') !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then
      raise exception 'line %: a return names the place the goods go to or leave from', v_no using errcode = 'DKG05';
    end if;
    if char_length(coalesce(e ->> 'note', '')) > 300 then
      raise exception 'line %: a note is at most 300 characters', v_no using errcode = 'DKG07';
    end if;
    if (e ->> 'return_line_id')::uuid = any (v_lines) then
      raise exception 'line %: a line id is used once in a return', v_no using errcode = 'DKG07';
    end if;
    v_lines := v_lines || (e ->> 'return_line_id')::uuid;
    v_sources := v_sources || (e ->> 'source_movement_id')::uuid;
  end loop;

  -- the same transport request answers what it answered; the same logical return answers what it recorded
  v_digest := md5(jsonb_build_array(p_kind, p_return_id, extract(epoch from p_occurred_at), (
    select jsonb_agg(l order by l ->> 'return_line_id') from jsonb_array_elements(p_lines) l))::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_return', v_digest);
  if v_done is not null then return v_done; end if;
  perform public.interworkspace_hold_orders(array(select public.interworkspace_orders_moved(p_workspace_id, v_sources)));
  perform public.goods_again_hold(p_workspace_id, p_kind, p_lines);
  perform pg_advisory_xact_lock(hashtextextended('stock_return:' || p_workspace_id::text || ':' || p_return_id::text, 0));
  select * into v_first from public.stock_returns where workspace_id = p_workspace_id and return_id = p_return_id;
  if v_first.id is not null then
    if v_first.digest <> v_digest then
      raise exception 'this return was already recorded with other content' using errcode = 'DKG16';
    end if;
    return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_return', v_digest, v_first.result);
  end if;
  if exists (select 1 from public.stock_reversals r where r.workspace_id = p_workspace_id and r.return_line_id = any (v_lines)) then
    raise exception 'a line id belongs to one return only' using errcode = 'DKG16';
  end if;

  -- the items, then the source movements, each in id order
  select array_agg(distinct m.item_id order by m.item_id) into v_items
    from public.stock_movements m where m.workspace_id = p_workspace_id and m.id = any (v_sources);
  if v_items is null or (select count(*) from public.stock_movements m
                          where m.workspace_id = p_workspace_id and m.id = any (v_sources))
                        <> (select count(distinct x) from unnest(v_sources) x) then
    raise exception 'a line names a movement of another business or none' using errcode = 'DKG04';
  end if;
  perform 1 from public.services where id = any (v_items) and workspace_id = p_workspace_id order by id for update;
  perform 1 from public.stock_movements where workspace_id = p_workspace_id and id = any (v_sources) order by id for update;

  v_no := 0;
  for e in select value from jsonb_array_elements(p_lines) loop
    v_no := v_no + 1;
    select * into v_src from public.stock_movements
     where id = (e ->> 'source_movement_id')::uuid and workspace_id = p_workspace_id;
    v_qty := (e ->> 'quantity')::numeric;
    v_line := (e ->> 'return_line_id')::uuid;
    if v_at < v_src.occurred_at then
      raise exception 'line %: a reversal is not dated before the movement it reverses', v_no using errcode = 'DKG07';
    end if;
    select inventory_unit into v_unit from public.services where id = v_src.item_id;
    -- what was reversed on this movement before, the source row being locked
    select coalesce(sum(r.quantity), 0) into v_prior from public.stock_reversals r
     where r.workspace_id = p_workspace_id and r.source_movement_id = v_src.id;
    -- and what an earlier line of this very return takes from the same movement
    v_prior := v_prior + coalesce((select sum((x ->> 'quantity')::numeric) from jsonb_array_elements(v_rows) x
                                    where x ->> 'source' = v_src.id::text), 0);
    v_links := jsonb_strip_nulls(jsonb_build_object('invoice_id', v_src.invoice_id, 'event_id', v_src.event_id,
      'receipt_line_id', v_src.receipt_line_id, 'purchase_line_id', v_src.purchase_line_id));

    if p_kind = 'customer' then
      -- goods a corrected return put back with the customer come back as the sold ones do
      if v_src.reason not in ('sale', 'correction') or not exists (select 1 from public.stock_locations l
           where l.id = v_src.to_location_id and l.kind = 'customer') then
        raise exception 'line %: a customer return follows a sale', v_no using errcode = 'DKG18';
      end if;
      select * into v_loc from public.stock_locations
       where id = (e ->> 'location')::uuid and workspace_id = p_workspace_id and active;
      if v_loc.id is null or public.stock_place_is_virtual(v_loc.id) or v_loc.id = v_transit then
        raise exception 'line %: the goods come back to a real place of this business', v_no using errcode = 'DKG05';
      end if;
      v_from := v_src.to_location_id; v_to := v_loc.id; v_reason := 'return_in';
    elsif p_kind = 'supplier' then
      if v_src.reason <> 'receipt' then
        raise exception 'line %: a supplier return follows a receipt', v_no using errcode = 'DKG18';
      end if;
      select * into v_loc from public.stock_locations
       where id = (e ->> 'location')::uuid and workspace_id = p_workspace_id and active;
      if v_loc.id is null or public.stock_place_is_virtual(v_loc.id) or v_loc.id = v_transit then
        raise exception 'line %: the goods leave from a real place of this business', v_no using errcode = 'DKG05';
      end if;
      v_from := v_loc.id; v_to := v_src.from_location_id; v_reason := 'return_out';
    else
      if v_src.reason = 'opening'
         or v_src.from_location_id = v_transit or v_src.to_location_id = v_transit then
        raise exception 'line %: this movement is not corrected here', v_no using errcode = 'DKG18';
      end if;
      -- what the chain of corrections started from decides, not the last link: reversing a take-out is
      -- taking goods back in (the take-out's own feature stays the condition), reversing an adjustment is
      -- approving one
      v_root := public.stock_correction_root_reason(p_workspace_id, v_src.id);
      if v_root in ('consumption', 'loss') and not public.feature_effective(p_workspace_id, 'stockTakeOut') then
        raise exception 'line %: taking goods out is off in this business, and so is reversing it', v_no using errcode = 'DKG01';
      end if;
      if v_root = 'adjustment' and not public.has_permission(p_workspace_id, 'approveStockAdjustments') then
        raise exception 'line %: reversing an adjustment is approving one', v_no using errcode = 'DKN01';
      end if;
      v_from := v_src.to_location_id; v_to := v_src.from_location_id; v_reason := 'correction';
    end if;

    -- the kind and the places are right: now the bound, the source row being locked
    if v_qty > v_src.quantity - v_prior then
      raise exception 'line %: only % can still be reversed on this movement', v_no, (v_src.quantity - v_prior)::text
        using errcode = 'DKG17';
    end if;
    -- the one stock path: the movement is written by stock_apply_lines, which also holds the piece rule, so a piece named on
    -- the line comes back, or goes back, with the goods
    v_mid := (public.stock_apply_lines(p_workspace_id, v_me, p_request_id, jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'item_id', v_src.item_id, 'lot_id', v_src.lot_id, 'variant_id', v_src.variant_id, 'from', v_from, 'to', v_to,
        'quantity', v_qty::text, 'line_no', v_no, 'expired_ack', true, 'units', e -> 'units'))),
      v_reason, v_at, v_links, 'return') -> 0 ->> 'id')::uuid;
    v_rows := v_rows || jsonb_build_array(jsonb_build_object('line', v_line, 'source', v_src.id, 'movement', v_mid,
      'quantity', v_qty, 'note', coalesce(e ->> 'note', '')));
    v_out := v_out || jsonb_build_array(jsonb_build_object('return_line_id', v_line, 'movement_id', v_mid,
      'source_movement_id', v_src.id, 'quantity', v_qty::text, 'remaining', (v_src.quantity - v_prior - v_qty)::text));
  end loop;

  v_result := jsonb_build_object('return_id', p_return_id, 'kind', p_kind, 'lines', v_out);
  insert into public.stock_returns (workspace_id, return_id, kind, digest, request_id, actor_member_id, occurred_at, result)
  values (p_workspace_id, p_return_id, p_kind, v_digest, p_request_id, v_me, v_at, v_result);
  insert into public.stock_reversals (workspace_id, return_id, return_line_id, kind, source_movement_id, movement_id, quantity, note, goods_again)
  select p_workspace_id, p_return_id, (x ->> 'line')::uuid, p_kind, (x ->> 'source')::uuid, (x ->> 'movement')::uuid,
         (x ->> 'quantity')::numeric, x ->> 'note',
         (select (l ->> 'again')::boolean from jsonb_array_elements(p_lines) l where (l ->> 'return_line_id')::uuid = (x ->> 'line')::uuid)
    from jsonb_array_elements(v_rows) x;
  perform public.goods_again_check(p_workspace_id, p_kind, p_lines);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_return', v_digest, v_result);
end;
$function$;
revoke execute on function public.stock_return_v1(uuid, uuid, uuid, text, jsonb, timestamptz) from public, anon;
grant execute on function public.stock_return_v1(uuid, uuid, uuid, text, jsonb, timestamptz) to authenticated;

-- restates 1424: 4 of 154 lines change
create or replace FUNCTION public.standalone_invoice_goods_post(p_workspace_id uuid, p_actor uuid, p_invoice_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inv public.invoices;
  v_code text;
  v_from uuid;
  v_to uuid;
  l jsonb;
  v_idx integer := 0;
  v_count integer := 0;
  v_item public.services;
  v_var uuid;
  v_lot uuid;
  v_qty numeric;
  v_inv_qty numeric;
  v_unit text;
  v_line_id text;
  v_units jsonb;
  v_base jsonb;
  v_parts jsonb;
  t record;
  v_state text;
  v_detail text;
  v_fact text;
  v_hint text;
  v_again text[];
begin
  select * into v_inv from public.invoices where id = p_invoice_id and workspace_id = p_workspace_id;
  if v_inv.id is null
     or not exists (select 1 from jsonb_array_elements(v_inv.lines) x where x ->> 'supply' = 'goods') then
    return 0;
  end if;
  if not public.feature_effective(p_workspace_id, 'stockManagement') then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'goods_off';
  end if;
  -- goods the customer kept from a cancelled invoice are on this one: they leave no shelf a second time
  v_again := public.invoice_goods_again(p_workspace_id, p_actor, p_invoice_id);
  -- #4561: with goods delivered on a delivery of their own, the issue takes nothing out
  if public.feature_effective(p_workspace_id, 'goodsDelivery') then
    return 0;
  end if;
  -- the place the business sells from: a place that holds stock and is in use
  select p.place_id, p.problem into v_from, v_code from public.invoice_sale_place(p_workspace_id) p;
  v_to := public.stock_place(p_workspace_id, 'customer');
  if v_from is null or v_to is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'stock_sale_place';
  end if;
  -- every item of the invoice and what it is made of locked first, in id order: opposing requests cannot deadlock
  perform public.sold_items_lock(p_workspace_id, (
    select jsonb_agg(jsonb_build_object('item_id', x #>> '{stock,item_id}', 'variant_id', x #>> '{stock,variant_id}'))
      from jsonb_array_elements(v_inv.lines) x where x ->> 'supply' = 'goods'), public.workspace_today(p_workspace_id));
  perform set_config('deskilo.invoice_links', 'on', true);
  for l in select e from jsonb_array_elements(v_inv.lines) e loop
    v_idx := v_idx + 1;
    continue when coalesce(l ->> 'supply', '') <> 'goods' or l #>> '{commercial,line_id}' = any (v_again);
    select * into v_item from public.services
     where id = (l #>> '{stock,item_id}')::uuid and workspace_id = p_workspace_id;
    v_var := nullif(l #>> '{stock,variant_id}', '')::uuid;
    v_lot := nullif(l #>> '{stock,lot_id}', '')::uuid;
    v_units := l #> '{stock,units}';
    v_qty := (l #>> '{commercial,quantity}')::numeric;
    v_unit := nullif(l #>> '{commercial,unit,code}', '');
    v_line_id := l #>> '{commercial,line_id}';
    v_base := jsonb_strip_nulls(jsonb_build_object('item_id', v_item.id, 'variant_id', v_var, 'from', v_from,
                                                   'to', v_to, 'invoice_line_id', v_line_id));
    begin
      v_parts := '[]'::jsonb;
      if exists (select 1 from public.item_composition_in_use(v_item.id, v_var, public.workspace_today(p_workspace_id))) then
        -- made of others: its components leave, all or none
        select coalesce(jsonb_agg(v_base - 'variant_id' || c.value order by c.ordinality), '[]'::jsonb) into v_parts
          from jsonb_array_elements(public.sold_line_parts(p_workspace_id, v_item.id, v_var, v_from, v_unit, v_qty,
                 public.workspace_today(p_workspace_id))) with ordinality c;
      elsif v_item.tracking = 'none' or v_lot is not null then
        v_parts := jsonb_build_array(v_base || jsonb_strip_nulls(jsonb_build_object(
          'lot_id', v_lot, 'quantity', trim_scale(v_qty)::text, 'unit', v_unit, 'units', v_units)));
      else
        v_inv_qty := public.stock_to_inventory(v_item.id, v_unit, v_qty);
        if jsonb_typeof(v_units) = 'array' then
          -- the pieces named: each part is the lot its pieces carry
          if jsonb_array_length(v_units) <> v_inv_qty then
            raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_stock_pieces';
          end if;
          select coalesce(jsonb_agg(v_base || jsonb_build_object('lot_id', g.lot_id, 'quantity', g.n::text,
                                    'unit', v_item.inventory_unit, 'units', g.units) order by g.first), '[]'::jsonb),
                 bool_or(g.lot_id is null)
            into v_parts, v_fact
            from (select p.lot_id, count(*) n, jsonb_agg(u.value order by u.o) units, min(u.o) first
                    from jsonb_array_elements(v_units) with ordinality u (value, o)
                    left join lateral (
                      select tu.lot_id from public.stock_tagged_units tu
                       where tu.workspace_id = p_workspace_id and tu.item_id = v_item.id
                         and tu.id = coalesce(
                               case when coalesce(u.value ->> 'piece_id', '') <> '' then (u.value ->> 'piece_id')::uuid end,
                               (select tg.piece_id from public.stock_tags tg
                                 where tg.workspace_id = p_workspace_id and tg.state = 'active' and tg.owner_kind = 'piece'
                                   and tg.code = public.stock_tag_normalize(u.value ->> 'tag')))) p on true
                   group by p.lot_id) g;
          if v_fact::boolean then
            raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_stock_pieces';
          end if;
        else
          -- the stock path's own choice: the earliest expiry first, a part per lot
          for t in select * from public.stock_take(p_workspace_id, v_item.id, v_from, v_inv_qty, v_var) loop
            if t.lot_id is null then
              raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_stock_not_enough';
            end if;
            v_parts := v_parts || jsonb_build_array(v_base || jsonb_build_object(
              'lot_id', t.lot_id, 'quantity', trim_scale(t.quantity)::text, 'unit', v_item.inventory_unit));
          end loop;
        end if;
      end if;
      perform public.stock_apply_lines(p_workspace_id, p_actor,
        md5('invoice_sale:' || p_invoice_id::text || ':' || v_line_id)::uuid, v_parts, 'sale', now(),
        jsonb_build_object('invoice_id', p_invoice_id), 'generic');
    -- the refusals the stock path names; anything else is a fault and stops the issue
    exception when sqlstate 'DKI01' or sqlstate 'DKG02' or sqlstate 'DKG03' or sqlstate 'DKG04' or sqlstate 'DKG05' or sqlstate 'DKG06'
              or sqlstate 'DKG07' or sqlstate 'DKG11' or sqlstate 'DKG12' or sqlstate 'DKG22' or sqlstate 'DKG23' or sqlstate 'DKG25'
              or sqlstate 'DKG26' then
      get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail,
        v_hint = pg_exception_hint;
      if v_state = 'DKI01' then
        raise;
      end if;
      v_fact := case
        when v_state = 'DKG03' then 'stock_not_enough'
        when v_state in ('DKG22', 'DKG23', 'DKG25', 'DKG26') then 'stock_pieces'
        when v_state = 'DKG06' then 'stock_lot'
        when v_state = 'DKG12' then 'variant'
        when v_state = 'DKG02' then 'unit'
        when v_state = 'DKG11' and coalesce(v_detail, '') like '%lot_expired%' then 'stock_lot_expired'
        when v_state = 'DKG11' and coalesce(v_detail, '') like '%units%' then 'stock_pieces'
        when v_state in ('DKG04', 'DKG05', 'DKG07', 'DKG11') then 'stock'
        end;
      if v_fact is null then
        raise;
      end if;
      if v_hint <> '' then
        -- the component that stopped the line, by its name
        raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_' || v_fact, hint = v_hint;
      end if;
      raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'line_' || v_idx || '_' || v_fact;
    end;
    v_count := v_count + 1;
  end loop;
  perform set_config('deskilo.invoice_links', 'off', true);
  -- #4436: what the lines took is frozen with the invoice
  perform public.invoice_goods_tracks_freeze(p_workspace_id, p_invoice_id);
  return v_count;
end
$function$;
revoke execute on function public.standalone_invoice_goods_post(uuid, uuid, uuid) from public, anon, authenticated;

select public.set_deskilo_schema_version(1504);
