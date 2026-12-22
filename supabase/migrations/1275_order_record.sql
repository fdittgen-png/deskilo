-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one nullable column; customer_order_history_v1 dropped and created again with two defaulted parameters, and without
--  them it answers the array it answered; the order's payment has two words more, void and credited, which an app of the
--  last release reads as no payment: it shows none, never "unpaid".)
--
-- An order's page tells the truth about its past and its payment.
--
--   * customer_orders.cancelled_by_member_id is the member who cancelled the order, written by the cancel. The history
--     reads it instead of the account that wrote the order last, so a later write names nobody else. An order cancelled
--     before this file takes the member of that account once, here.
--   * customer_order_history_v1 answers by page when asked: p_limit events (50 at most, and 50 when only the cursor is
--     given), newest first, before the event p_before names, as {events, next}; next is the cursor of the following
--     page, null on the last. A cursor is {at, rank, id}: the events one transaction wrote share their instant, the rank
--     tells them apart, and the id two deliveries of one instant.
--   * customer_order_payment answers `void` for a cancelled invoice, with nothing paid and nothing open. The credit notes
--     that stand reduce what is owed, and what was paid counts against the rest; once they reach the total the state is
--     `credited`. A credit note that was itself cancelled does not count.

-- ── who cancelled ──────────────────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (who cancelled an order is as readable as when and why)
alter table public.customer_orders add column cancelled_by_member_id uuid;
comment on column public.customer_orders.cancelled_by_member_id is
  'The member who cancelled the order; null for an order not cancelled, or cancelled by an account that is no member.';

-- The stamp of the system columns rests meanwhile: filling the person is no change anybody made to these orders.
alter table public.customer_orders disable trigger zz_system_columns_stamp;
update public.customer_orders o
   set cancelled_by_member_id = (select m.id from public.members m
                                  where m.workspace_id = o.workspace_id and m.user_id = o.modified_by_user limit 1)
 where o.status = 'cancelled' and o.cancelled_by_member_id is null;
alter table public.customer_orders enable trigger zz_system_columns_stamp;

-- restates 1125: the cancel writes the member who cancels
create or replace function public.cancel_customer_order_v1(p_workspace_id uuid, p_order_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_o public.customer_orders;
begin
  v_actor := public.customer_order_actor(p_workspace_id);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if v_o.status <> 'confirmed' then
    raise exception 'only a confirmed order that was not invoiced is cancelled' using errcode = 'DKQ03';
  end if;
  if exists (select 1 from public.goods_deliveries d
              where d.workspace_id = p_workspace_id and d.source_kind = 'order' and d.source_id = v_o.id) then
    raise exception 'goods were delivered from this order: invoice it' using errcode = 'DKQ03';
  end if;
  if char_length(coalesce(btrim(p_reason), '')) > 500 then
    raise exception 'the reason is too long' using errcode = 'DKQ06', detail = 'reason';
  end if;
  delete from public.customer_order_revisions r where r.order_id = v_o.id and r.status = 'draft';
  update public.customer_orders
     set status = 'cancelled', cancelled_at = now(), cancel_reason = coalesce(btrim(p_reason), ''),
         cancelled_by_member_id = v_actor.id
   where id = v_o.id;
  return jsonb_build_object('order_id', v_o.id, 'status', 'cancelled');
end
$fn$;
revoke execute on function public.cancel_customer_order_v1(uuid, uuid, text) from public, anon;
grant execute on function public.cancel_customer_order_v1(uuid, uuid, text) to authenticated;

-- ── the history ────────────────────────────────────────────────────────────────────────────────────────────────────
-- The events of [o], read from the rows its commands wrote. Rows a single transaction writes share one instant; the
-- rank keeps the story's own order among them: an amendment before its confirmation, a delivery and the invoicing after
-- the confirmation they follow. The id tells two events of one instant and one rank apart. It decides nothing about who
-- may read: its one caller did.
create or replace function public.customer_order_events(o public.customer_orders)
returns table (kind text, at timestamptz, rank integer, id uuid, member_id uuid, revision integer, reason text,
               delivery_id uuid, invoice_id uuid, invoice_number text)
language sql stable set search_path = public as $fn$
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
  union all
  select 'confirmed', r.confirmed_at, 2 * r.revision, r.id, r.confirmed_by_member_id, r.revision, null, null, null, null
    from public.customer_order_revisions r where r.order_id = o.id and r.status = 'confirmed'
  union all
  select 'delivered', d.delivered_at, 1000000, d.id, d.delivered_by_member_id, null, null, d.id, null, null
    from public.goods_deliveries d
   where d.workspace_id = o.workspace_id and d.source_kind = 'order' and d.source_id = o.id
  union all
  select 'invoiced', i.invoiced_at, 2000000, i.invoice_id, i.invoiced_by_member_id, null, null, null, i.invoice_id, v.number
    from public.customer_order_invoicings i join public.invoices v on v.id = i.invoice_id
   where i.order_id = o.id
  union all
  select 'cancelled', o.cancelled_at, 3000000, o.id, o.cancelled_by_member_id, null, o.cancel_reason, null, null, null
   where o.cancelled_at is not null;
$fn$;
revoke execute on function public.customer_order_events(public.customer_orders) from public, anon, authenticated;

-- restates 1240: the events come from customer_order_events, and by page when p_limit or p_before is given. Dropped
-- first: defaulted parameters beside the old signature would make a call by the two names ambiguous.
drop function if exists public.customer_order_history_v1(uuid, uuid);
create function public.customer_order_history_v1(
  p_workspace_id uuid, p_order_id uuid, p_limit integer default null, p_before jsonb default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_o public.customer_orders;
  v_paged boolean := p_limit is not null or p_before is not null;
  v_limit integer := least(greatest(coalesce(p_limit, 50), 1), 50);
  v_at timestamptz;
  v_rank integer;
  v_id uuid;
  v_events jsonb;
  v_next jsonb;
begin
  if not public.customer_orders_readable(p_workspace_id) then
    raise exception 'reading orders needs the right to issue or read finances' using errcode = 'DKN01';
  end if;
  select * into v_o from public.customer_orders o where o.id = p_order_id and o.workspace_id = p_workspace_id;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if p_before is not null then
    begin
      v_at := (p_before ->> 'at')::timestamptz;
      v_rank := (p_before ->> 'rank')::integer;
      v_id := (p_before ->> 'id')::uuid;
    exception when data_exception then
      v_at := null;
    end;
    if v_at is null or v_rank is null or v_id is null then
      raise exception 'the page to continue from is not one this history gave' using errcode = 'DKQ06', detail = 'before';
    end if;
  end if;

  with found as (
    select e.*, row_number() over (order by e.at desc, e.rank desc, e.id desc) as n
      from public.customer_order_events(v_o) e
     where p_before is null or (e.at, e.rank, e.id) < (v_at, v_rank, v_id)
  )
  select coalesce(jsonb_agg(
             jsonb_build_object('kind', f.kind, 'at', f.at, 'member_id', f.member_id,
               'actor', (select coalesce(nullif(btrim(public.profile_person_name(p)), ''), nullif(btrim(p.display_name), ''))
                           from public.members m join public.profiles p on p.id = m.user_id
                          where m.id = f.member_id and m.workspace_id = p_workspace_id))
             || jsonb_strip_nulls(jsonb_build_object('revision', f.revision, 'reason', f.reason,
                  'delivery_id', f.delivery_id, 'invoice_id', f.invoice_id, 'invoice_number', f.invoice_number))
             -- a page is newest first; the whole history stays oldest first
             order by case when v_paged then f.n else -f.n end)
           filter (where not v_paged or f.n <= v_limit), '[]'::jsonb),
         -- the last event of a full page, when another follows it
         (select jsonb_build_object('at', l.at, 'rank', l.rank, 'id', l.id) from found l
           where l.n = v_limit and exists (select 1 from found x where x.n > v_limit))
    into v_events, v_next
    from found f;
  if not v_paged then return v_events; end if;
  return jsonb_build_object('events', v_events, 'next', v_next);
end;
$fn$;
revoke execute on function public.customer_order_history_v1(uuid, uuid, integer, jsonb) from public, anon;
grant execute on function public.customer_order_history_v1(uuid, uuid, integer, jsonb) to authenticated;

-- ── the payment ────────────────────────────────────────────────────────────────────────────────────────────────────
-- restates 1248: a cancelled invoice is void, and the credit notes that stand reduce what is owed
create or replace function public.customer_order_payment(o public.customer_orders)
returns jsonb language sql stable set search_path = public as $fn$
  select coalesce((
    select jsonb_build_object(
             'state', case when x.voided then 'void'
                           when x.credited > 0 and x.owed <= 0 then 'credited'
                           when x.open_minor <= 0 then 'paid' when x.paid_minor = 0 then 'unpaid' else 'partly' end,
             'invoice_id', x.invoice_id, 'paid_minor', x.paid_minor, 'open_minor', greatest(x.open_minor, 0))
      from (select v.id as invoice_id, v.voided_at is not null as voided, c.credited, w.owed, p.paid as paid_minor,
                   case when v.voided_at is not null
                             or (m.status = 'confirmed' and (m.resolution <> 'under_accepted' or m.writeoff_at is not null))
                        then 0 else w.owed - p.paid end as open_minor
              from public.customer_order_invoicings i
              join public.invoices v on v.id = i.invoice_id
              left join public.invoice_matches m on m.invoice_id = v.id
              -- a credit note's total is negative; one that was itself cancelled credits nothing
              cross join lateral (select coalesce(-sum(n.total_cents), 0)::bigint as credited from public.invoices n
                                   where n.workspace_id = v.workspace_id and n.credit_of_invoice_id = v.id
                                     and n.voided_at is null) c
              cross join lateral (select v.total_cents - c.credited as owed) w
              -- an overpayment pays what is owed, no more
              cross join lateral (select case when v.voided_at is null and m.status = 'confirmed'
                                              then greatest(least(m.paid_cents, w.owed), 0)::bigint
                                              else 0::bigint end as paid) p
             where i.order_id = o.id) x),
    jsonb_build_object('state', 'none', 'invoice_id', null, 'paid_minor', 0, 'open_minor', 0));
$fn$;
revoke execute on function public.customer_order_payment(public.customer_orders) from public, anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1275);
