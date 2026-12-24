-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a table, a column, an event type, one new command and one new read; an app of the last release applies a note as before
--  and reads the same fields; a note on a held or paid bill, refused until now, is accepted)
--
-- The credit note of a supplier counts, also when its bill is held or already paid.
--   * A held bill is compared again with the accepted goods, less the notes applied to it (purchase_variance); when they
--     agree, the hold ends and an event says so.
--   * The part of a note above what remains of its bill is what the supplier owes the business (purchase_supplier_credits).
--     What is left of it is worked out from the allocations that used it (purchase_supplier_credit_left).
--   * use_supplier_credit_v1 settles a later bill of the same supplier with it; reverse_purchase_allocation_v1 gives it back.
--   * A note is booked and its tax counted once, when it was applied; the later use only settles the later bill.

-- ── what a supplier owes ────────────────────────────────────────────────────
create table public.purchase_supplier_credits (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null,
  supplier_id uuid not null,
  credit_document_id uuid not null unique,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  amount_cents bigint not null check (amount_cents > 0),
  unique (workspace_id, id),
  foreign key (workspace_id, credit_document_id) references public.purchase_documents (workspace_id, id) on delete cascade,
  foreign key (workspace_id, supplier_id) references public.suppliers (workspace_id, id)
);
select public.ensure_system_columns('purchase_supplier_credits');
select public.ensure_table_guards('public.purchase_supplier_credits', array['viewFinances', 'managePurchases'], null);
create index purchase_supplier_credits_supplier on public.purchase_supplier_credits (workspace_id, supplier_id);
create index purchase_documents_original on public.purchase_documents (original_document_id) where original_document_id is not null;

-- What a supplier owes keeps its note and amount: a use is an allocation, never a smaller amount here.
create function public.purchase_supplier_credits_guard() returns trigger language plpgsql set search_path = public as $fn$
begin
  raise exception 'what a supplier owes is never edited; use it for a bill' using errcode = 'DKD01';
end;
$fn$;
revoke execute on function public.purchase_supplier_credits_guard() from public, anon, authenticated;
create trigger purchase_supplier_credits_guard before update on public.purchase_supplier_credits
  for each row execute function public.purchase_supplier_credits_guard();

-- audience: all row readers (which credit of the supplier settled the bill, read by whoever reads the allocation)
alter table public.purchase_settlement_allocations add column supplier_credit_id uuid;
alter table public.purchase_settlement_allocations
  add constraint purchase_settlement_allocations_supplier_credit_fkey
  foreign key (workspace_id, supplier_credit_id) references public.purchase_supplier_credits (workspace_id, id);
create index purchase_settlement_allocations_supplier_credit
  on public.purchase_settlement_allocations (supplier_credit_id) where supplier_credit_id is not null;
drop index public.purchase_settlement_allocations_one_credit;
create index purchase_settlement_allocations_credit
  on public.purchase_settlement_allocations (credit_document_id) where credit_document_id is not null;
-- a reversal names what it takes back: the payment, or the credit of the supplier
alter table public.purchase_settlement_allocations drop constraint purchase_settlement_allocations_source_check;
alter table public.purchase_settlement_allocations add constraint purchase_settlement_allocations_source_check check (
  (kind = 'offset') = (invoice_id is not null)
  and (kind <> 'credit' or credit_document_id is not null)
  and (credit_document_id is null or kind in ('credit', 'reversal'))
  and (payment_id is null) = (kind = 'offset' or credit_document_id is not null)
  and (supplier_credit_id is null or credit_document_id is not null)
  and (kind <> 'reversal' or credit_document_id is null or supplier_credit_id is not null));

-- A note settles never more than its amount in all, and what a supplier owes never more than is left of it, also when two
-- sessions use it at once: the second waits for the row of the first and counts what it used.
create function public.purchase_allocation_credit_check() returns trigger
language plpgsql security definer set search_path = public as $fn$
declare
  c public.purchase_supplier_credits;
  v_most bigint;
begin
  if new.credit_document_id is null then return new; end if;
  perform 1 from public.purchase_documents where id = new.credit_document_id for update;
  if new.supplier_credit_id is not null then
    select * into c from public.purchase_supplier_credits where id = new.supplier_credit_id for update;
    if c.credit_document_id is distinct from new.credit_document_id then
      raise exception 'the credit is of another credit note' using errcode = 'DKD01';
    end if;
    v_most := public.purchase_supplier_credit_left(c.id);
  else
    select coalesce(sum(l.gross_cents), 0) into v_most from public.purchase_lines l where l.purchase_id = new.credit_document_id;
    v_most := v_most - coalesce((select sum(a.amount_cents) from public.purchase_settlement_allocations a
                                  where a.credit_document_id = new.credit_document_id), 0);
  end if;
  if new.amount_cents > v_most then
    raise exception 'a credit note settles never more than its amount in all' using errcode = 'DKD01';
  end if;
  return new;
end;
$fn$;
revoke execute on function public.purchase_allocation_credit_check() from public, anon, authenticated;
create trigger purchase_allocation_credit_check before insert on public.purchase_settlement_allocations
  for each row execute function public.purchase_allocation_credit_check();

-- What is left of what a supplier owes: its amount less every use that was not taken back.
create function public.purchase_supplier_credit_left(p_credit_id uuid) returns bigint
language sql stable security definer set search_path = public as $fn$
  select c.amount_cents - coalesce((select sum(a.amount_cents) from public.purchase_settlement_allocations a
                                     where a.supplier_credit_id = c.id), 0)::bigint
    from public.purchase_supplier_credits c where c.id = p_credit_id;
$fn$;
revoke execute on function public.purchase_supplier_credit_left(uuid) from public, anon, authenticated;

-- ── the event type ──────────────────────────────────────────────────────────
do $types$
declare
  r record;
  v_def text;
begin
  for r in select * from (values
    ('events', 'events_type_check', 'type'),
    ('validation_policies', 'validation_policies_event_type_check', 'event_type')
  ) as c(table_name, constraint_name, column_name) loop
    select pg_get_constraintdef(oid) into v_def from pg_constraint
     where conrelid = ('public.' || r.table_name)::regclass and conname = r.constraint_name;
    if v_def is null or position('CHECK (' in v_def) <> 1 then
      raise exception 'the event type constraint % is not there', r.constraint_name using errcode = 'P0001';
    end if;
    if position(quote_literal('purchase_hold_ended') in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, 'purchase_hold_ended'));
    end if;
  end loop;
end
$types$;

-- recorded once it is done, never waiting; read by whoever reads the money or approves the bills
-- BEGIN EVENT TYPE ROWS (one row per event type; a new type is one more row)
insert into public.event_type_entries (event_type, waits_for_decision, view_permissions) values
('purchase_hold_ended', false, '{viewFinances,approveExpenses}')
on conflict (event_type) do update
  set waits_for_decision = excluded.waits_for_decision, view_permissions = excluded.view_permissions;
-- END EVENT TYPE ROWS

-- ── the accepted goods against what was billed ──────────────────────────────
-- What a bill charges before tax, less the notes applied to it. A line captured with its gross only counts its gross less its tax.
create function public.purchase_billed_net_cents(p_purchase_id uuid) returns bigint
language sql stable security definer set search_path = public as $fn$
  select coalesce(sum(case when d.id = p_purchase_id then 1 else -1 end
                      * coalesce(l.net_cents, l.gross_cents - coalesce(l.tax_cents, 0))), 0)::bigint
    from public.purchase_documents d
    join public.purchase_lines l on l.purchase_id = d.id
   where d.id = p_purchase_id
      or (d.original_document_id = p_purchase_id and d.kind = 'credit_note' and d.state = 'approved');
$fn$;
revoke execute on function public.purchase_billed_net_cents(uuid) from public, anon, authenticated;

-- Whether a bill agrees with the accepted goods of its order, and what those goods leave to charge once the order's other
-- approved bills are counted. The one comparison for the hold and for its end; no row for a bill without an order.
create function public.purchase_variance(p_purchase_id uuid) returns table (agrees boolean, expected_cents bigint)
language sql stable security definer set search_path = public as $fn$
  select o.currency = d.currency
           and abs(public.purchase_billed_net_cents(d.id) - x.expected) * 100
               <= coalesce((public.setting_value(d.workspace_id, 'purchase.variance_tolerance_percent') #>> '{}')::numeric, 0) * x.expected,
         x.expected
    from public.purchase_documents d
    join public.purchase_orders o on o.id = d.purchase_order_id and o.workspace_id = d.workspace_id
   cross join lateral (
     select greatest(public.purchase_order_expected_cents(o.id)
              - coalesce((select sum(public.purchase_billed_net_cents(b.id)) from public.purchase_documents b
                           where b.workspace_id = d.workspace_id and b.purchase_order_id = o.id
                             and b.kind = 'bill' and b.state = 'approved' and b.id <> d.id), 0), 0)::bigint as expected) x
   where d.id = p_purchase_id;
$fn$;
revoke execute on function public.purchase_variance(uuid) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.purchase_variance_hold(p_obligation_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  o public.purchase_obligations;
  d public.purchase_documents;
  v_order public.purchase_orders;
  v_expected bigint;
  v_agrees boolean;
begin
  select * into o from public.purchase_obligations where id = p_obligation_id for update;
  if o.id is null or o.creditor_kind <> 'supplier' or o.state <> 'open' then return; end if;
  select * into d from public.purchase_documents where id = o.purchase_id;
  if d.id is null or d.kind <> 'bill' or d.purchase_order_id is null then return; end if;
  select * into v_order from public.purchase_orders
   where id = d.purchase_order_id and workspace_id = d.workspace_id;
  if v_order.id is null then return; end if;
  -- one approval of the order at a time: two bills approved together against the same received goods are matched
  -- one after the other, so the second counts the first as an earlier approved bill
  perform 1 from public.purchase_orders where id = d.purchase_order_id and workspace_id = d.workspace_id for update;
  select x.agrees, x.expected_cents into v_agrees, v_expected from public.purchase_variance(d.id) x;
  if v_agrees then return; end if;
  update public.purchase_obligations
     set state = 'held', hold_reason = 'variance', hold_expected_cents = v_expected
   where id = o.id;
end;
$function$;

-- ── what a note did ─────────────────────────────────────────────────────────
-- What an applied note settled of its bill, what the supplier owed for it, what is left of that and where it was used.
create function public.purchase_credit_note_json(p_purchase_id uuid) returns jsonb
language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
           'purchase_id', d.id, 'reference', d.original_reference, 'bill_id', d.original_document_id, 'currency', d.currency,
           'applied_cents', coalesce((select sum(a.amount_cents) from public.purchase_settlement_allocations a
                                       where a.credit_document_id = d.id and a.supplier_credit_id is null), 0),
           'supplier_credit_id', c.id,
           'owed_cents', coalesce(c.amount_cents, 0),
           'left_cents', coalesce(public.purchase_supplier_credit_left(c.id), 0),
           'uses', coalesce((select jsonb_agg(jsonb_build_object(
                'allocation_id', a.id, 'obligation_id', a.obligation_id, 'purchase_id', b.id, 'reference', b.original_reference,
                'amount_cents', a.amount_cents, 'used_on', (a.created_datetime at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date)
                order by a.created_datetime, a.id)
              from public.purchase_settlement_allocations a
              join public.purchase_obligations o on o.id = a.obligation_id
              join public.purchase_documents b on b.id = o.purchase_id
             where a.supplier_credit_id = c.id and a.kind = 'credit'
               and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id)), '[]'::jsonb))
    from public.purchase_documents d
    join public.workspaces w on w.id = d.workspace_id
    left join public.purchase_supplier_credits c on c.credit_document_id = d.id
   where d.id = p_purchase_id and d.kind = 'credit_note' and d.state = 'approved';
$fn$;
revoke execute on function public.purchase_credit_note_json(uuid) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.apply_supplier_credit_note_v1(p_workspace_id uuid, p_credit_id uuid, p_revision integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  d public.purchase_documents;
  b public.purchase_documents;
  o public.purchase_obligations;
  v_amount bigint;
  v_paid bigint;
  v_settles bigint;
  v_noted bigint;
  v_alloc uuid;
  v_owed uuid;
  v_ended boolean := false;
  v_agrees boolean;
  v_expected bigint;
  v_result jsonb;
  v_rule text;
begin
  if auth.uid() is null then perform public.refuse('DKN01', null, 'not signed in'); end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then perform public.refuse('DKN01', null, 'not an active member'); end if;
  if not public.feature_effective(p_workspace_id, 'purchases') then
    perform public.refuse('DKN01', null, 'purchases are switched off in this space');
  end if;
  if not public.has_permission(p_workspace_id, 'approveExpenses') then
    perform public.refuse('DKN01', null, 'you may not decide purchases');
  end if;
  v_digest := md5(v_me::text || p_credit_id::text || coalesce(p_revision, 0)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'apply_credit', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into d from public.purchase_documents
   where id = p_credit_id and workspace_id = p_workspace_id for update;
  if d.id is null then perform public.refuse('DKG11', '{"field": "purchase", "reason": "unknown"}'::jsonb, 'unknown purchase'); end if;
  if d.kind <> 'credit_note' then perform public.refuse('DKG11', '{"field": "kind", "reason": "not_a_credit_note"}'::jsonb, 'only a credit note is applied to a bill'); end if;
  if d.state <> 'draft' then raise exception 'this credit note is already decided' using errcode = 'DKD01'; end if;
  if d.revision <> coalesce(p_revision, 0) then
    raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', d.revision)::text;
  end if;
  if d.submitter_member_id = v_me then
    select coalesce(sum(l.gross_cents), 0)::bigint into v_amount from public.purchase_lines l where l.purchase_id = d.id;
    v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, v_amount, d.currency);
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'approveExpenses', v_me,
        'another person must apply a credit note you captured');
    end if;
  end if;
  if d.original_document_id is null then perform public.refuse('DKG11', '{"field": "original_document_id", "reason": "missing"}'::jsonb, 'name the bill this credit note reverses'); end if;
  if d.supplier_id is null then perform public.refuse('DKG11', '{"field": "supplier_id", "reason": "missing"}'::jsonb, 'a credit note needs its supplier'); end if;

  select * into b from public.purchase_documents
   where id = d.original_document_id and workspace_id = p_workspace_id;
  if b.id is null or b.kind <> 'bill' or b.state <> 'approved' then
    perform public.refuse('DKD01', null, 'the bill must be approved first');
  end if;
  if b.supplier_id is distinct from d.supplier_id then
    perform public.refuse('DKG11', '{"field": "supplier_id", "reason": "not_the_bills"}'::jsonb, 'the credit note and its bill have the same supplier');
  end if;
  if b.currency <> d.currency then perform public.refuse('DKG11', '{"field": "currency", "reason": "not_the_bills"}'::jsonb, 'the credit note is in the currency of its bill'); end if;
  select * into o from public.purchase_obligations
   where purchase_id = b.id and workspace_id = p_workspace_id and creditor_kind = 'supplier'
   for update;
  if o.id is null then perform public.refuse('DKG11', '{"field": "original_document_id", "reason": "no_payable"}'::jsonb, 'the bill has no payable'); end if;
  if o.state not in ('open', 'held') then perform public.refuse('DKD01', jsonb_build_object('state', o.state), 'this payable is not open'); end if;

  select coalesce(sum(gross_cents), 0) into v_amount
    from public.purchase_lines where purchase_id = d.id;
  if v_amount <= 0 then perform public.refuse('DKG11', '{"field": "lines", "reason": "missing"}'::jsonb, 'a credit note needs an amount'); end if;
  perform public.purchase_check_rates(d.id);
  select coalesce(sum(a.amount_cents), 0) into v_paid
    from public.purchase_settlement_allocations a
   where a.workspace_id = o.workspace_id and a.obligation_id = o.id;
  select coalesce(sum(l.gross_cents), 0) into v_noted
    from public.purchase_documents n join public.purchase_lines l on l.purchase_id = n.id
   where n.workspace_id = p_workspace_id and n.original_document_id = b.id and n.kind = 'credit_note' and n.state = 'approved';
  if v_noted + v_amount > o.amount_cents then
    perform public.refuse('DKG11', jsonb_build_object('field', 'lines', 'reason', 'too_much', 'left_cents', o.amount_cents - v_noted),
      'the credit note is larger than its bill, with the notes before it');
  end if;
  -- up to what remains it settles the bill; the supplier owes the rest
  v_settles := least(v_amount, greatest(o.amount_cents - v_paid, 0));

  update public.purchase_documents
     set state = 'approved', decided_by_member_id = v_me, decided_at = now(),
         submitted_by_member_id = d.submitter_member_id,
         supplier_snapshot = b.supplier_snapshot, recipient_snapshot = b.recipient_snapshot
   where id = d.id;
  if v_settles > 0 then
    insert into public.purchase_settlement_allocations
      (workspace_id, obligation_id, kind, amount_cents, credit_document_id,
       request_id, actor_member_id)
    values (o.workspace_id, o.id, 'credit', v_settles, d.id, p_request_id, v_me)
    returning id into v_alloc;
  end if;
  if v_amount > v_settles then
    insert into public.purchase_supplier_credits (workspace_id, supplier_id, credit_document_id, currency, amount_cents)
    values (o.workspace_id, d.supplier_id, d.id, d.currency, v_amount - v_settles)
    returning id into v_owed;
  end if;
  if o.state = 'held' and o.hold_reason = 'variance' then
    -- one comparison of an order's bills at a time, as when a bill is approved
    perform 1 from public.purchase_orders where id = b.purchase_order_id and workspace_id = p_workspace_id for update;
    select x.agrees, x.expected_cents into v_agrees, v_expected from public.purchase_variance(b.id) x;
    v_ended := coalesce(v_agrees, false);
    update public.purchase_obligations
       set hold_expected_cents = coalesce(v_expected, hold_expected_cents),
           state = case when v_ended then 'open' else state end,
           release_reason = case when v_ended then left(d.original_reference, 300) else release_reason end,
           released_by_member_id = case when v_ended then v_me else released_by_member_id end,
           released_at = case when v_ended then now() else released_at end
     where id = o.id;
  end if;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  if v_ended then
    perform public.record_applied_event(p_workspace_id, 'purchase_hold_ended', v_me, v_me,
      jsonb_build_object('purchase_id', b.id, 'reference', b.original_reference, 'credit_id', d.id,
        'credit_reference', d.original_reference, 'amount_cents', v_amount, 'currency', d.currency));
  end if;
  if v_rule in ('sole', 'test_side') then
    perform public.record_sole_decision(p_workspace_id, v_me, 'credit_applied', v_amount, d.currency, d.id);
  end if;

  select public.purchase_obligation_json(po) into v_result
    from public.purchase_obligations po where po.id = o.id;
  v_result := jsonb_build_object('allocation_id', v_alloc, 'purchase_id', d.id,
                                 'state', 'approved', 'obligation', v_result, 'hold_ended', v_ended,
                                 'supplier_credit_id', v_owed, 'credit', public.purchase_credit_note_json(d.id));
  return public.purchase_request_end(p_workspace_id, p_request_id, 'apply_credit', v_digest, v_result);
end;
$function$;

-- ── using it for a later bill ───────────────────────────────────────────────
-- Settles [p_amount_cents] of an open payable with what its supplier owes. Who may pay the bill may do this, under the same
-- rule about the person who approved it.
create function public.use_supplier_credit_v1(
  p_workspace_id uuid, p_credit_id uuid, p_obligation_id uuid, p_revision integer, p_amount_cents bigint, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  c public.purchase_supplier_credits;
  o public.purchase_obligations;
  v_units bigint;
  v_most bigint;
  v_alloc uuid;
  v_result jsonb;
  v_rule text;
begin
  v_me := public.command_actor(p_workspace_id, 'recordOutgoingPayments', 'purchases',
    'using a supplier''s credit is not available', 'using a supplier''s credit is not available');
  v_digest := md5(v_me::text || p_credit_id::text || p_obligation_id::text || coalesce(p_revision, 0)::text || coalesce(p_amount_cents, 0)::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'use_credit', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into c from public.purchase_supplier_credits where id = p_credit_id and workspace_id = p_workspace_id for update;
  if c.id is null then
    perform public.refuse('DKG11', '{"field": "credit", "reason": "unknown"}'::jsonb, 'unknown supplier credit');
  end if;
  select * into o from public.purchase_obligations where id = p_obligation_id and workspace_id = p_workspace_id for update;
  if o.id is null then
    perform public.refuse('DKG11', '{"field": "obligation", "reason": "unknown"}'::jsonb, 'unknown obligation');
  end if;
  if o.creditor_supplier_id is distinct from c.supplier_id then
    perform public.refuse('DKG11', '{"field": "obligation", "reason": "another_supplier"}'::jsonb, 'the credit is used for a bill of the same supplier');
  end if;
  if o.currency <> c.currency then
    perform public.refuse('DKG11', '{"field": "currency", "reason": "not_the_credits"}'::jsonb, 'the credit is used for a bill in its currency');
  end if;
  if o.state = 'held' then
    perform public.refuse('DKX10', jsonb_build_object('obligation_id', o.id, 'hold_reason', o.hold_reason),
      'this payable is held until a person who approves expenses releases it');
  end if;
  if o.state <> 'open' then
    perform public.refuse('DKD01', jsonb_build_object('state', o.state), 'this payable is not open');
  end if;
  v_units := coalesce((public.setting_value(p_workspace_id, 'purchase.payment_checker_from_units') #>> '{}')::bigint, 0);
  if v_units > 0
     and o.amount_cents >= v_units * power(10, public.currency_minor_digits((select w.currency_code from public.workspaces w where w.id = p_workspace_id)))::bigint
     and exists (select 1 from public.purchase_documents pd where pd.id = o.purchase_id and pd.decided_by_member_id = v_me) then
    v_rule := public.may_decide_own(p_workspace_id, 'recordOutgoingPayments', v_me);
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'recordOutgoingPayments', v_me,
        'another person than the approver settles a payable this size', p_limit_counts => false);
    end if;
  end if;
  if o.revision <> coalesce(p_revision, 0) then
    raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', o.revision)::text;
  end if;
  if coalesce(p_amount_cents, 0) <= 0 then
    perform public.refuse('DKG11', '{"field": "amount", "reason": "not_positive"}'::jsonb, 'the amount must be positive');
  end if;
  v_most := public.purchase_supplier_credit_left(c.id);
  if p_amount_cents > v_most then
    perform public.refuse('DKG11', jsonb_build_object('field', 'amount', 'reason', 'above_credit', 'left_cents', v_most), 'the amount exceeds what is left of the credit');
  end if;
  select o.amount_cents - coalesce(sum(a.amount_cents), 0) into v_most
    from public.purchase_settlement_allocations a where a.workspace_id = o.workspace_id and a.obligation_id = o.id;
  if p_amount_cents > v_most then
    perform public.refuse('DKG11', jsonb_build_object('field', 'amount', 'reason', 'above_remaining', 'remaining_cents', v_most), 'the amount exceeds what remains of the payable');
  end if;

  insert into public.purchase_settlement_allocations
    (workspace_id, obligation_id, kind, amount_cents, credit_document_id, supplier_credit_id, request_id, actor_member_id)
  values (o.workspace_id, o.id, 'credit', p_amount_cents, c.credit_document_id, c.id, p_request_id, v_me)
  returning id into v_alloc;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  if v_rule in ('sole', 'test_side') then
    perform public.record_sole_decision(p_workspace_id, v_me, 'credit_applied', p_amount_cents, o.currency, o.purchase_id);
  end if;

  select jsonb_build_object('allocation_id', v_alloc, 'obligation', public.purchase_obligation_json(po),
                            'credit', public.purchase_credit_note_json(c.credit_document_id)) into v_result
    from public.purchase_obligations po where po.id = o.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'use_credit', v_digest, v_result);
end;
$fn$;
revoke execute on function public.use_supplier_credit_v1(uuid, uuid, uuid, integer, bigint, uuid) from public, anon;
grant execute on function public.use_supplier_credit_v1(uuid, uuid, uuid, integer, bigint, uuid) to authenticated;

CREATE OR REPLACE FUNCTION public.reverse_purchase_allocation_v1(p_workspace_id uuid, p_allocation_id uuid, p_revision integer, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  a public.purchase_settlement_allocations;
  o public.purchase_obligations;
  c public.ledger_entries;
  v_ledger uuid;
  v_alloc uuid;
  v_result jsonb;
  v_rule text;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member'; end if;
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'you may not record outgoing payments';
  end if;
  if btrim(coalesce(p_reason, '')) = '' then raise exception 'state why it is reversed'; end if;
  v_digest := md5(v_me::text || p_allocation_id::text || coalesce(p_revision, 0)::text
                  || btrim(p_reason));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'reverse', v_digest);
  if v_done is not null then return v_done; end if;

  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into a from public.purchase_settlement_allocations
   where id = p_allocation_id and workspace_id = p_workspace_id;
  if a.id is null then raise exception 'unknown allocation'; end if;
  select * into o from public.purchase_obligations
   where id = a.obligation_id and workspace_id = p_workspace_id for update;
  -- what a supplier owes, used for a bill, is given back; a note set against its own bill stays
  if a.kind <> 'payment' and not (a.kind = 'credit' and a.supplier_credit_id is not null) then raise exception 'only a payment can be reversed'; end if;
  if o.creditor_member_id = v_me then
    -- the amount compared is the whole claim, so that a payment in parts is judged as one
    v_rule := public.may_decide_own(p_workspace_id, 'recordOutgoingPayments', v_me, o.amount_cents, o.currency);
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'recordOutgoingPayments', v_me,
        'another person must reverse the payment of your own claim');
    end if;
  end if;
  if o.revision <> coalesce(p_revision, 0) then raise exception 'stale revision'; end if;
  if exists (select 1 from public.purchase_settlement_allocations r
              where r.original_allocation_id = a.id) then
    raise exception 'this payment is already reversed';
  end if;
  if o.creditor_kind = 'member' and public.purchase_obligation_invoice(o) is not null then
    raise exception 'this claim is already applied to an invoice';
  end if;
  if o.creditor_kind = 'member' then
    select * into c from public.ledger_entries where id = o.legacy_member_credit_id;
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period,
       occurred_on, vat_percent)
    values (o.workspace_id, o.creditor_member_id, 'credit', 'reimbursement', a.amount_cents::int,
            left(btrim(p_reason), 200), c.period, null, 0)
    returning id into v_ledger;
  end if;
  insert into public.purchase_settlement_allocations
    (workspace_id, obligation_id, payment_id, kind, amount_cents, original_allocation_id,
     credit_document_id, supplier_credit_id, ledger_entry_id, reason, request_id, actor_member_id)
  values (o.workspace_id, o.id, a.payment_id, 'reversal', -a.amount_cents, a.id,
          a.credit_document_id, a.supplier_credit_id, v_ledger, left(btrim(p_reason), 300), p_request_id, v_me)
  returning id into v_alloc;
  update public.outgoing_payments set state = 'reversed', revision = revision + 1
   where id = a.payment_id;
  update public.purchase_obligations set revision = revision + 1 where id = o.id;
  if v_rule in ('sole', 'test_side') then
    perform public.record_sole_decision(p_workspace_id, v_me, 'payment_reversed', a.amount_cents, o.currency, o.purchase_id);
  end if;

  select public.purchase_obligation_json(po) into v_result
    from public.purchase_obligations po where po.id = o.id;
  v_result := jsonb_build_object('allocation_id', v_alloc, 'obligation', v_result);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'reverse', v_digest, v_result);
end;
$function$;

-- What the suppliers owe the business, for whoever reads the payables: first what is not used up, the newest first.
create function public.supplier_credits_v1(p_workspace_id uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_rows jsonb;
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not coalesce(public.has_permission(p_workspace_id, 'viewFinances')
                     or public.has_permission(p_workspace_id, 'managePurchases'), false)
     or public.feature_effective(p_workspace_id, 'purchases') is not true then
    raise exception using errcode = '42501', message = 'supplier payables are not available';
  end if;
  select coalesce(jsonb_agg(public.purchase_credit_note_json(c.credit_document_id)
                            || jsonb_build_object('supplier_id', c.supplier_id, 'supplier_name', s.name)
                            order by public.purchase_supplier_credit_left(c.id) = 0, c.created_datetime desc, c.id), '[]'::jsonb)
    into v_rows
    from public.purchase_supplier_credits c
    join public.suppliers s on s.id = c.supplier_id
   where c.workspace_id = p_workspace_id;
  return jsonb_build_object('rows', v_rows);
end;
$fn$;
revoke execute on function public.supplier_credits_v1(uuid) from public, anon;
grant execute on function public.supplier_credits_v1(uuid) to authenticated;

-- ── the day a note's tax counts ─────────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.purchase_settlements(p_workspace_id uuid, p_purchase_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(purchase_id uuid, allocation_id uuid, day date, amount_cents bigint, recorded timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with ws as (
    select coalesce(nullif(w.timezone, ''), 'UTC') as tz from public.workspaces w where w.id = p_workspace_id
  ), live as (
    select a.id, a.amount_cents, a.created_datetime, o.purchase_id as settles, a.credit_document_id, a.supplier_credit_id,
           coalesce(p.reported_paid_on, (a.created_datetime at time zone ws.tz)::date) as day
      from ws
      join public.purchase_settlement_allocations a on a.workspace_id = p_workspace_id and a.amount_cents > 0
      join public.purchase_obligations o on o.id = a.obligation_id
      left join public.outgoing_payments p on p.workspace_id = a.workspace_id and p.id = a.payment_id
     where (p_purchase_id is null or o.purchase_id = p_purchase_id or a.credit_document_id = p_purchase_id)
       and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id)
  )
  select x.doc, x.id, x.day, x.amount_cents, x.created_datetime
    from (select live.settles as doc, live.* from live
          union all
          -- the later use of what a supplier owes settles the later bill; the note itself was settled when it was applied
          select live.credit_document_id, live.* from live where live.credit_document_id is not null and live.supplier_credit_id is null
          union all
          select c.credit_document_id, c.id, c.amount_cents, c.created_datetime, null, null, null, (c.created_datetime at time zone ws.tz)::date
            from ws join public.purchase_supplier_credits c on c.workspace_id = p_workspace_id) x
   where p_purchase_id is null or x.doc = p_purchase_id;
$function$;

-- ── the functions that read it ──────────────────────────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text
language sql as $$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) = 1
              then replace(p_def, p_old, p_new) end;
$$;

do $patch$
declare
  v_new text;
begin
  -- a note is booked once it is applied, also when all of it went to what the supplier owes
  v_new := pg_get_functiondef('public.compute_postings(uuid, uuid, date, date)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_new, $a$                  and exists (select 1 from public.purchase_settlement_allocations a
                               where a.credit_document_id = pd.id)))$a$,
    $b$                  and (exists (select 1 from public.purchase_settlement_allocations a
                                where a.credit_document_id = pd.id)
                       or exists (select 1 from public.purchase_supplier_credits c
                                   where c.credit_document_id = pd.id))))$b$);
  if v_new is null then
    raise exception 'compute_postings is not the function this patch was written for' using errcode = 'P0001';
  end if;
  execute v_new;

  -- the notes of a bill, and which credit settled it
  v_new := pg_get_functiondef('public.purchase_obligation_json(purchase_obligations)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_new, $a$    'applied_invoice', v_inv,$a$,
    $b$    'applied_invoice', v_inv,
    'credit_notes', case when p_ob.creditor_kind = 'supplier' then coalesce((
        select jsonb_agg(public.purchase_credit_note_json(n.id) order by n.decided_at, n.id) from public.purchase_documents n
         where n.workspace_id = p_ob.workspace_id and n.original_document_id = p_ob.purchase_id
           and n.kind = 'credit_note' and n.state = 'approved'), '[]'::jsonb) else '[]'::jsonb end,$b$);
  v_new := pg_temp.anchor_replace(v_new, $a$'original_allocation_id', a.original_allocation_id,$a$,
    $b$'original_allocation_id', a.original_allocation_id,
        'supplier_credit_id', a.supplier_credit_id,$b$);
  v_new := pg_temp.anchor_replace(v_new, $a$then a.kind else p.method end$a$,
    $b$then a.kind
                       when a.credit_document_id is not null then 'credit' else p.method end$b$);
  if v_new is null then
    raise exception 'purchase_obligation_json is not the function this patch was written for' using errcode = 'P0001';
  end if;
  execute v_new;

  -- what the note did, on its own page
  v_new := pg_get_functiondef('public.purchase_detail_v1(uuid, uuid)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_new, $a$where a.workspace_id = d.workspace_id and a.credit_document_id = d.id),$a$,
    $b$where a.workspace_id = d.workspace_id and a.credit_document_id = d.id
        union all
        select 1 from public.purchase_supplier_credits c where c.workspace_id = d.workspace_id and c.credit_document_id = d.id),
    'credit', case when v_wide then public.purchase_credit_note_json(d.id) end,$b$);
  if v_new is null then
    raise exception 'purchase_detail_v1 is not the function this patch was written for' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1339);
