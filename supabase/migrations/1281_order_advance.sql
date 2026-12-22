-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a new table, two new functions, and three keys more in the payment of an order, advance_minor, advance_pending_minor and
--  advances, which an app of the last release does not read. The confirmation of a payment asks for less than before.)
--
-- Money received before an order is invoiced is recorded from the order.
--
--   * record_order_payment_v1 records a payment of a confirmed order that has no invoice, through
--     record_standalone_payment_v1, whose checks and confirmation hold as they are. The payment is a credit of the customer
--     and nothing else: no receivable, no VAT, no fee, no invoice.
--   * customer_order_payments links the payment to the order.
--   * The payments of one order never pass its total together (DKC18, the detail says what is left). One that awaits its
--     confirmation counts; one refused, withdrawn, taken back or moved to another customer does not.
--   * customer_order_payment says what is left of the confirmed ones: advance_minor in all, and advances, each payment with
--     what is left of it. advance_pending_minor is what still awaits its confirmation. The words of its state do not
--     change, and nothing is applied to the invoice by itself.
--   * respond_to_event no longer waits for the subject's own yes on a payment when the subject has no login, as no customer
--     has: nobody could ever give it. The business's validation rule decides alone, as it does for a payment matched to an
--     invoice. A reservation, a service charge and the deletion of a usage record can go against the person and stay as
--     they are.

-- ── the link ────────────────────────────────────────────────────────────────────────────────────────────────────────
-- audience: who issues and who reads the finances, as the orders; written only by record_order_payment_v1
create table public.customer_order_payments (
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  order_id uuid not null,
  -- the payment as it was recorded; its credit names the same event once it is confirmed
  event_id uuid not null references public.events(id) on delete cascade,
  request_id uuid not null,
  primary key (event_id),
  constraint customer_order_payments_request unique (workspace_id, request_id),
  foreign key (workspace_id, order_id) references public.customer_orders (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('customer_order_payments');
create index customer_order_payments_order_idx on public.customer_order_payments (workspace_id, order_id);
select public.ensure_table_guards('public.customer_order_payments', array['issueInvoices', 'viewFinances'], null);

-- ── what each payment of an order counts for ────────────────────────────────────────────────────────────────────────
-- Per payment recorded from the order: who recorded it, its credit once confirmed, what it counts for against the order's
-- total, and what is left of the credit. A credit that was moved to another customer, or taken back, counts for nothing.
create function public.customer_order_advances(o public.customer_orders)
returns table (event_id uuid, actor_member_id uuid, payment_id uuid, counted_minor bigint, left_minor bigint, recorded_at timestamptz)
language sql stable set search_path = public as $fn$
  select e.id, e.actor_member_id, le.id,
         case when e.status = 'pending' or (le.id is not null and not g.gone)
              then (e.payload ->> 'amount_cents')::bigint else 0 end,
         case when le.id is not null and not g.gone
              then greatest(le.amount_cents - public.payment_used_cents(le.id), 0)::bigint else 0 end,
         p.created_datetime
    from public.customer_order_payments p
    join public.events e on e.id = p.event_id
    left join public.ledger_entries le
      on le.event_id = e.id and le.kind = 'credit' and le.category = 'payment' and e.status = 'confirmed'
   cross join lateral (
     select exists (select 1 from public.ledger_credit_moves m where m.from_credit_id = le.id)
         or exists (select 1 from public.counter_payment_reversals r where r.payment_ledger_id = le.id)
         or exists (select 1 from public.bank_line_payment_reversals b where b.payment_ledger_id = le.id) as gone) g
   where p.workspace_id = o.workspace_id and p.order_id = o.id;
$fn$;
revoke execute on function public.customer_order_advances(public.customer_orders) from public, anon, authenticated;

-- ── the payment of an order ─────────────────────────────────────────────────────────────────────────────────────────
-- restates 1278: the advances are added, with an invoice and without one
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
    jsonb_build_object('state', 'none', 'invoice_id', null, 'paid_minor', 0, 'open_minor', 0))
  || (select jsonb_build_object(
               'advance_minor', coalesce(sum(a.left_minor), 0),
               -- one that counts and has no credit yet awaits its confirmation
               'advance_pending_minor', coalesce(sum(a.counted_minor) filter (where a.payment_id is null), 0),
               'advances', coalesce(jsonb_agg(jsonb_build_object('payment_id', a.payment_id, 'left_minor', a.left_minor)
                                              order by a.recorded_at, a.payment_id)
                                    filter (where a.left_minor > 0), '[]'::jsonb))
        from public.customer_order_advances(o) a);
$fn$;
revoke execute on function public.customer_order_payment(public.customer_orders) from public, anon, authenticated;

-- ── recording one ───────────────────────────────────────────────────────────────────────────────────────────────────
-- Records p_amount_cents received for a confirmed order that has no invoice; answers the payment's event. The same request
-- answers the same payment, also once the order was invoiced or cancelled since.
create function public.record_order_payment_v1(p_workspace_id uuid, p_order_id uuid, p_amount_cents integer, p_method text,
  p_paid_on date, p_note text, p_request_id uuid)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_actor uuid;
  v_o public.customer_orders;
  v_first public.customer_order_payments;
  v_rev public.customer_order_revisions;
  v_left bigint;
  v_event uuid;
begin
  -- the right to issue, before anything is told of the order
  v_actor := (public.customer_order_actor(p_workspace_id)).id;
  -- under the order's lock: two payments of one order are counted one after the other
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;

  select * into v_first from public.customer_order_payments p
   where p.workspace_id = p_workspace_id and p.request_id = p_request_id;
  if v_first.event_id is not null then
    -- a payment knows its request by who recorded it: another member's request of the same id would record a second one
    if v_first.order_id <> v_o.id or not exists (
         select 1 from public.customer_order_advances(v_o) a
          where a.event_id = v_first.event_id and a.actor_member_id = v_actor) then
      raise exception 'this request id was used for another payment' using errcode = 'DKC15';
    end if;
    -- answers the first payment, or refuses other words under its request
    return public.record_standalone_payment_v1(p_workspace_id, v_o.subject_member_id, p_amount_cents, p_note, p_method,
                                               p_paid_on, null, p_request_id);
  end if;

  if v_o.order_type = 'return' then
    raise exception 'a return order is not paid' using errcode = 'DKQ11';
  end if;
  if v_o.status <> 'confirmed' or exists (select 1 from public.customer_order_invoicings i where i.order_id = v_o.id) then
    raise exception 'only a confirmed order without an invoice takes a payment in advance' using errcode = 'DKQ03';
  end if;
  -- the revision in force, also while an amendment is open: the money came in for what was confirmed
  select * into v_rev from public.customer_order_revisions r
   where r.order_id = v_o.id and r.status = 'confirmed' and r.superseded_at is null;
  -- a payment is in the business's currency, and an amount is never converted
  if upper(public.customer_order_revision_currency(v_rev))
     is distinct from (select upper(w.currency_code) from public.workspaces w where w.id = p_workspace_id) then
    raise exception 'the order is in another currency than the business takes payments in'
      using errcode = 'DKQ06', detail = 'currency';
  end if;
  v_left := greatest(coalesce((v_rev.frozen #>> '{totals,total_cents}')::bigint, 0)
                     - (select coalesce(sum(a.counted_minor), 0) from public.customer_order_advances(v_o) a), 0);
  if p_amount_cents > v_left then
    raise exception 'the payments of an order do not pass its total' using errcode = 'DKC18', detail = v_left::text;
  end if;

  v_event := public.record_standalone_payment_v1(p_workspace_id, v_o.subject_member_id, p_amount_cents, p_note, p_method,
                                                 p_paid_on, null, p_request_id);
  insert into public.customer_order_payments (workspace_id, order_id, event_id, request_id)
  values (p_workspace_id, v_o.id, v_event, p_request_id)
  on conflict do nothing;
  -- the same request sent for two orders at once: the second finds the payment linked to the first
  if not found then
    raise exception 'this request id was used for another payment' using errcode = 'DKC15';
  end if;
  return v_event;
end;
$fn$;
revoke execute on function public.record_order_payment_v1(uuid, uuid, integer, text, date, text, uuid) from public, anon;
grant execute on function public.record_order_payment_v1(uuid, uuid, integer, text, date, text, uuid) to authenticated;

-- ── who confirms a payment ──────────────────────────────────────────────────────────────────────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.respond_to_event(uuid, boolean)'::regprocedure),
    $o$    and v_event.actor_member_id <> v_event.subject_member_id;
$o$,
    $n$    and v_event.actor_member_id <> v_event.subject_member_id
    -- nobody can say yes to a payment for a subject without a login: the business's rule then decides alone
    and not (v_event.type = 'payment' and exists (
      select 1 from public.members m where m.id = v_event.subject_member_id and m.user_id is null));
$n$);
  if v_def is null then raise exception '1281: the respond_to_event anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

-- ── the workspace export carries the links (as the orders, under exportData) ────────────────────────────────────────
-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('customer_order_payments', null);
-- END EXPORT TABLE ROWS

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1281);
