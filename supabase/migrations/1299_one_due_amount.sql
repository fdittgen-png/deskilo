-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no signature changes. An app of the last release that works out an amount due without the credit notes is told that the
--  amount changed when it asks for more than is due; what it records for the right amount is taken.)
--
-- An invoice has one amount due and a credit note one amount to pay back, both worked out from what is recorded:
--   * invoice_settled_cents: what credit notes and payments have settled of an invoice, less what was paid back.
--   * invoice_still_due_cents: the total less that and less what awaits an approval, never below zero.
--   * credit_note_refund_due_cents: what the customer has beyond the total, given to the newest credit note first.
--   * match_invoice_part measures the first payment of an invoice against the amount due, as it did every further one.
--   * settle_credit_invoice and request_refund pay back what is due and refuse nothing at all (DKI11).
--   * business_receivable_rows lists a credit note only while something is to be paid back on it.
--   * The reminders and the customer figures find the credit notes by the invoice they credit.
--   * workspace_recorded_payments_v1 leaves out a part paid from an account credit: its money was already recorded.
--   * offset_member_claim_v1 offsets against the same amount due.
--   * The late money of a lapsed deposit or place is still counted, though its invoice, credited in full, owes nothing.
-- The refusals of the functions written whole here carry codes instead of the general one; their words are unchanged.

-- What is settled of an invoice: its live credit notes, less what was paid back on them, and the confirmed payments, less
-- what of them was kept as a credit on the account. A credit note carried by a settlement counts there, not here. A payout
-- that awaits its approval counts as paid back, so the same money is not promised twice. A credit kept from a payment that
-- awaits its approval is already left out: until the approval less is paid back, never more.
create function public.invoice_settled_cents(p_invoice_id uuid)
returns bigint language sql stable security definer set search_path = public as $fn$
  select (coalesce((select sum(-c.total_cents - coalesce(abs(r.paid_cents), 0))
                      from public.invoices c
                      left join public.invoice_matches r on r.invoice_id = c.id and r.resolution = 'refunded'
                     where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id and c.total_cents < 0
                       and c.currency = i.currency and c.voided_at is null and c.settled_by_invoice_id is null), 0)
          + coalesce((select m.paid_cents from public.invoice_matches m
                       where m.invoice_id = i.id and m.status = 'confirmed'), 0)
          - coalesce((select sum(le.amount_cents) from public.ledger_entries le
                       where le.kind = 'credit' and le.category = 'adjustment'
                         and le.id in (select p.credit_ledger_id from public.invoice_match_payments p
                                        where p.invoice_id = i.id
                                       union
                                       select m.credit_ledger_id from public.invoice_matches m
                                        where m.invoice_id = i.id)), 0))::bigint
    from public.invoices i where i.id = p_invoice_id;
$fn$;
revoke execute on function public.invoice_settled_cents(uuid) from public, anon, authenticated;
grant execute on function public.invoice_settled_cents(uuid) to service_role;

-- What an invoice still waits for: its total less what is settled and less the payments that await their approval.
-- restates 0718
create or replace function public.invoice_still_due_cents(p_invoice_id uuid)
returns bigint language sql stable security definer set search_path = public as $fn$
  select greatest(i.total_cents
         - public.invoice_settled_cents(i.id)
         -- a first payment that awaits its approval
         - coalesce((select m.paid_cents from public.invoice_matches m
                      where m.invoice_id = i.id and m.status <> 'confirmed'), 0)
         -- and every further one
         - coalesce((select sum(p.amount_cents) from public.invoice_match_payments p
                       join public.events e on e.id = p.event_id
                      where p.invoice_id = i.id and e.status = 'pending'
                        and coalesce(e.payload ->> 'additional', 'false') = 'true'), 0), 0)::bigint
    from public.invoices i where i.id = p_invoice_id;
$fn$;
revoke execute on function public.invoice_still_due_cents(uuid) from public, anon, authenticated;

-- What is to be paid back on a credit note: what its invoice has beyond its total, the newest credit note first, at most
-- its own amount less what was paid back on it. A credit note that names no invoice, or whose invoice a settlement
-- carries, is to be paid back whole. Zero for a cancelled one, one a settlement carries, and any other document.
create function public.credit_note_refund_due_cents(p_invoice_id uuid)
returns bigint language sql stable security definer set search_path = public as $fn$
  with note as (
    select c.id, c.workspace_id, c.currency, c.issued_at, c.credit_of_invoice_id
      from public.invoices c
     where c.id = p_invoice_id and c.total_cents < 0 and c.voided_at is null and c.settled_by_invoice_id is null
  ), siblings as (
    -- the note itself and every other live credit note of its invoice, each with what is not paid back on it yet
    select c.id, c.issued_at, -c.total_cents - coalesce(abs(r.paid_cents), 0) as open_cents
      from note n
      join public.invoices c
        on c.id = n.id
        or (c.workspace_id = n.workspace_id and c.credit_of_invoice_id = n.credit_of_invoice_id
            and c.total_cents < 0 and c.currency = n.currency
            and c.voided_at is null and c.settled_by_invoice_id is null)
      left join public.invoice_matches r on r.invoice_id = c.id and r.resolution = 'refunded'
  )
  select coalesce((
    select greatest(case
             when o.id is null or o.settled_by_invoice_id is not null then s.open_cents
             else least(s.open_cents,
                        public.invoice_settled_cents(o.id) - o.total_cents
                        - coalesce((select sum(x.open_cents) from siblings x
                                     where (x.issued_at, x.id) > (s.issued_at, s.id)), 0))
           end, 0)
      from note n
      join siblings s on s.id = n.id
      left join public.invoices o on o.id = n.credit_of_invoice_id), 0)::bigint;
$fn$;
revoke execute on function public.credit_note_refund_due_cents(uuid) from public, anon, authenticated;
grant execute on function public.credit_note_refund_due_cents(uuid) to service_role;

-- ── a payment is measured against the amount due ────────────────────────────────────────────────────────────────────

-- restates 0797: 24 of 183 lines change
create or replace function public.match_invoice_part(p_actor members, p_invoice_id uuid, p_payment_ledger_id uuid, p_resolution text, p_note text DEFAULT ''::text, p_amount_cents integer DEFAULT NULL::integer, p_claim_source uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
as $fn$
declare
  v_invoice public.invoices;
  v_existing public.invoice_matches;
  v_payment public.ledger_entries;
  v_paid int;
  v_due int;
  v_actor public.members := p_actor;
  v_actor_name text;
  v_note text := btrim(coalesce(p_note, ''));
  v_has_policy boolean;
  v_event_id uuid;
  v_credit_id uuid := null;
  v_additional boolean := false;
  v_left bigint;
begin
  -- #3671: one lock order everywhere: the invoice, its aggregate, then the
  -- payment; two parts against one remainder wait for each other.
  select * into v_invoice from public.invoices where id = p_invoice_id for update;
  select * into v_existing from public.invoice_matches
    where invoice_id = p_invoice_id for update;
  -- #3556 — whether the invoice takes a match is one rule, shared with a
  -- claim: unknown, voided, settled; #506 only a STANDING partial (not
  -- written off) accepts more; #3671 an invoice a waiting part already
  -- covers takes nothing more, not even an intended overpayment.
  case public.invoice_match_blocker(p_invoice_id)
    when 'unknown' then raise exception 'unknown invoice' using errcode = 'DKB02';
    when 'voided' then raise exception 'invoice is voided' using errcode = 'DKI03';
    when 'settled' then raise exception 'invoice is settled' using errcode = 'DKI04';
    when 'matched' then raise exception 'invoice already matched' using errcode = 'DKI06';
    when 'nothing_due' then raise exception 'nothing is due on this invoice' using errcode = 'DKI06';
    else null;
  end case;
  v_additional := v_existing.invoice_id is not null;
  -- One amount due for the first payment and for every further one: less the credit notes, the payments and the parts
  -- that await their approval.
  v_due := public.invoice_still_due_cents(p_invoice_id);
  -- #3556 — who matches was decided by the caller: match_invoice checks
  -- the permission of the person; a claim's settlement names the payer.

  -- #512 — settlement sources: registered payments AND account credits
  -- (category 'adjustment': credit-note excess) — the imputation of an
  -- avoir on any outstanding invoice, past months included.
  select * into v_payment from public.ledger_entries
    where id = p_payment_ledger_id
      and workspace_id = v_invoice.workspace_id
      and member_id = v_invoice.member_id
      and kind = 'credit' and category in ('payment', 'adjustment')
    for update;
  if v_payment.id is null then raise exception 'unknown payment' using errcode = 'DKB02'; end if;
  -- A credit already BAKED into an issued invoice (negative line at
  -- derivation) was spent there — it cannot settle a second document.
  if exists (
    select 1 from public.invoices i
    where v_payment.allocation_mode = 'legacy' and i.member_id = v_invoice.member_id
      and i.period = v_payment.period
      and i.voided_at is null
      and i.issued_at > v_payment.created_at) then
    raise exception 'credit already deducted on an issued invoice' using errcode = 'DKB02';
  end if;
  -- #3671: a payment may settle several invoices, each its own part; what
  -- is left of it is its amount less the parts already taken. Without an
  -- amount the whole remainder settles this invoice, as before.
  v_left := v_payment.amount_cents - public.payment_used_cents(p_payment_ledger_id);
  if v_left <= 0 or exists (select 1 from public.invoice_match_payments
                             where payment_ledger_id = p_payment_ledger_id
                               and invoice_id = p_invoice_id) then
    raise exception 'payment already matched' using errcode = 'DKI06';
  end if;
  if p_amount_cents is not null and (p_amount_cents <= 0 or p_amount_cents > v_left) then
    raise exception 'the amount is more than what is left of the payment' using errcode = 'DKB02';
  end if;
  v_paid := coalesce(p_amount_cents, v_left);

  if p_resolution not in
      ('exact','over_forced','over_credit_note','under_accepted') then
    raise exception 'unknown resolution' using errcode = 'DKB02';
  end if;
  -- An app of the last release leaves the credit notes out of what it shows as due: the payment that settles a credited
  -- invoice looks to it like a part. It is recorded as what it is. Without a credit note the word sent stays refused.
  if p_resolution = 'under_accepted' and v_paid = v_due and exists (
       select 1 from public.invoices c
        where c.workspace_id = v_invoice.workspace_id and c.credit_of_invoice_id = p_invoice_id
          and c.voided_at is null) then
    p_resolution := 'exact';
  end if;
  -- All amount rules compare against what is STILL DUE (#506).
  if p_resolution = 'exact' and v_paid <> v_due then
    raise exception 'amount does not match the invoice' using errcode = 'DK409';
  end if;
  if p_resolution in ('over_forced','over_credit_note')
     and v_paid <= v_due then
    raise exception 'amount does not exceed the invoice' using errcode = 'DK409';
  end if;
  if p_resolution = 'under_accepted' and v_paid >= v_due then
    raise exception 'amount is not below the invoice' using errcode = 'DK409';
  end if;
  if p_resolution in ('over_forced','under_accepted') and v_note = '' then
    raise exception 'a note is required' using errcode = 'DKB02';
  end if;

  select coalesce(display_name, '') into v_actor_name
    from public.profiles where id = v_actor.user_id;

  if p_resolution = 'over_credit_note' then
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents,
       description, period, allocation_mode)
    values
      (v_invoice.workspace_id, v_invoice.member_id, 'credit',
       'adjustment', v_paid - v_due,
       'Credit note ' || v_invoice.number
         || case when v_note = '' then '' else ' — ' || v_note end,
       to_char(public.workspace_today(v_invoice.workspace_id), 'YYYY-MM'), v_payment.allocation_mode)
    returning id into v_credit_id;
  end if;

  v_has_policy := exists (
    select 1 from public.validation_policies vp
    where vp.workspace_id = v_invoice.workspace_id
      and (vp.event_type = 'invoice_payment' or vp.event_type is null));

  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id,
     payload, status, decided_at)
  values
    (v_invoice.workspace_id, 'invoice_payment', 'submitted',
     v_actor.id, v_invoice.member_id,
     jsonb_build_object(
       'invoice_id', v_invoice.id,
       'number', v_invoice.number,
       'due_cents', v_due,
       'paid_cents', v_paid,
       'amount_cents', v_paid,
       'payment_ledger_id', p_payment_ledger_id,
       'resolution', p_resolution,
       'note', v_note,
       'additional', v_additional)
     -- #3556 — a part a claim applied names its claim (the intent or the
     -- declared payment), so the history tells it from a person's match.
     || case when p_claim_source is null then '{}'::jsonb
             else jsonb_build_object('claim_source', p_claim_source) end,
     case when v_has_policy then 'pending' else 'confirmed' end,
     case when v_has_policy then null else now() end)
  returning id into v_event_id;

  -- The junction row reserves the payment even while pending.
  insert into public.invoice_match_payments
    (workspace_id, invoice_id, payment_ledger_id, amount_cents,
     resolution, note, event_id, credit_ledger_id, by_name)
  values
    (v_invoice.workspace_id, p_invoice_id, p_payment_ledger_id, v_paid,
     p_resolution, v_note, v_event_id, v_credit_id, v_actor_name);

  if v_additional then
    -- The aggregate moves only when the payment stands.
    if not v_has_policy then
      update public.invoice_matches
        set paid_cents = paid_cents + v_paid,
            resolution = p_resolution,
            note = case when v_note = '' then note else v_note end,
            payment_ledger_id = p_payment_ledger_id,
            credit_ledger_id = coalesce(v_credit_id, credit_ledger_id),
            matched_at = now(),
            by_name = v_actor_name
        where invoice_id = p_invoice_id;
    end if;
  else
    insert into public.invoice_matches
      (workspace_id, invoice_id, paid_cents, resolution, note, status,
       event_id, credit_ledger_id, payment_ledger_id, by_name)
    values
      (v_invoice.workspace_id, p_invoice_id, v_paid, p_resolution,
       v_note, case when v_has_policy then 'pending' else 'confirmed' end,
       v_event_id, v_credit_id, p_payment_ledger_id, v_actor_name);
  end if;
end;
$fn$;
revoke execute on function public.match_invoice_part(public.members, uuid, uuid, text, text, integer, uuid)
  from public, anon, authenticated;

-- ── a payout pays back what is due ──────────────────────────────────────────────────────────────────────────────────

-- Pays credit note p_invoice_id out: a refund on the customer's account and the match that says so, for what is due back.
-- restates 0436: 11 of 84 lines change
create or replace function public.settle_credit_invoice(p_invoice_id uuid, p_note text DEFAULT ''::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
as $fn$
declare
  v_invoice public.invoices;
  v_actor public.members;
  v_actor_name text;
  v_note text := btrim(coalesce(p_note, ''));
  v_has_policy boolean;
  v_event_id uuid;
  v_payout_id uuid;
  v_amount int;
begin
  select * into v_invoice from public.invoices where id = p_invoice_id;
  -- An unknown document is refused in the words for another business's.
  v_actor := public.issuing_member(v_invoice.workspace_id);
  -- The credited invoice is locked with its credit note, by id: a payment of it, or the payout of another of its credit
  -- notes, is counted before or after this one, never beside it.
  perform 1 from public.invoices i
   where i.id in (p_invoice_id, v_invoice.credit_of_invoice_id) order by i.id for update;
  select * into v_invoice from public.invoices where id = p_invoice_id;
  if v_invoice.voided_at is not null then
    raise exception 'invoice is voided' using errcode = 'DKI03';
  end if;
  if v_invoice.total_cents >= 0 then
    raise exception 'not a credit note' using errcode = 'DKB02';
  end if;
  if exists (select 1 from public.invoice_matches
              where invoice_id = p_invoice_id) then
    raise exception 'invoice already matched' using errcode = 'DKI06';
  end if;
  v_amount := public.credit_note_refund_due_cents(p_invoice_id);
  if v_amount <= 0 then
    raise exception 'nothing is to be paid back on this credit note' using errcode = 'DKI11';
  end if;
  select coalesce(display_name, '') into v_actor_name
    from public.profiles where id = v_actor.user_id;

  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents,
     description, period)
  values
    (v_invoice.workspace_id, v_invoice.member_id, 'charge',
     'refund', v_amount,
     'Refund ' || v_invoice.number
       || case when v_note = '' then '' else ' — ' || v_note end,
     to_char(now(), 'YYYY-MM'))
  returning id into v_payout_id;

  v_has_policy := exists (
    select 1 from public.validation_policies vp
    where vp.workspace_id = v_invoice.workspace_id
      and vp.event_type = 'invoice_payment');

  insert into public.events
    (workspace_id, type, action, actor_member_id, subject_member_id,
     payload, status, decided_at)
  values
    (v_invoice.workspace_id, 'invoice_payment', 'submitted',
     v_actor.id, v_invoice.member_id,
     jsonb_build_object(
       'invoice_id', v_invoice.id,
       'number', v_invoice.number,
       'due_cents', v_invoice.total_cents,
       'paid_cents', v_amount,
       'amount_cents', v_amount,
       'resolution', 'refunded',
       'note', v_note),
     case when v_has_policy then 'pending' else 'confirmed' end,
     case when v_has_policy then null else now() end)
  returning id into v_event_id;

  insert into public.invoice_matches
    (workspace_id, invoice_id, paid_cents, resolution, note, status,
     event_id, credit_ledger_id, by_name)
  values
    (v_invoice.workspace_id, p_invoice_id, v_amount, 'refunded',
     v_note, case when v_has_policy then 'pending' else 'confirmed' end,
     v_event_id, v_payout_id, v_actor_name);
end;
$fn$;
revoke execute on function public.settle_credit_invoice(uuid, text) from public, anon;
grant execute on function public.settle_credit_invoice(uuid, text) to authenticated;

-- Asks for the payout of credit note p_invoice_id: done at once, or held for its approval where the business has a rule.
-- restates 0181
create or replace function public.request_refund(p_invoice_id uuid, p_note text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
as $fn$
declare v_inv public.invoices; v_actor public.members; v_id uuid; v_payload jsonb; v_amount int;
begin
  select * into v_inv from public.invoices where id = p_invoice_id;
  -- An unknown document is refused in the words for another business's.
  v_actor := public.my_active_member(v_inv.workspace_id);
  if not public.has_permission(v_inv.workspace_id, 'issueInvoices') then raise exception 'not allowed to refund' using errcode = 'DKN01'; end if;
  v_amount := abs(v_inv.total_cents);
  -- Whoever approves reads what will be paid out, and is not asked about nothing. A cancelled or paid out credit note is
  -- refused by the payout itself, in its own words.
  if v_inv.total_cents < 0 and v_inv.voided_at is null
     and not exists (select 1 from public.invoice_matches m where m.invoice_id = p_invoice_id) then
    v_amount := public.credit_note_refund_due_cents(p_invoice_id);
    if v_amount <= 0 then
      raise exception 'nothing is to be paid back on this credit note' using errcode = 'DKI11';
    end if;
  end if;
  v_payload := jsonb_build_object('invoice_id', p_invoice_id, 'number', v_inv.number, 'amount_cents', v_amount, 'note', left(coalesce(p_note, ''), 300));
  if public.validation_requires(v_inv.workspace_id, 'refund', v_amount) then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (v_inv.workspace_id, 'refund', 'submitted', v_actor.id, v_inv.member_id, v_payload, 'pending') returning id into v_id;
    return jsonb_build_object('pending', true, 'event_id', v_id);
  end if;
  perform public.settle_credit_invoice(p_invoice_id, p_note);
  perform public.record_applied_event(v_inv.workspace_id, 'refund', v_actor.id, v_inv.member_id, v_payload);
  return jsonb_build_object('pending', false);
end $fn$;
revoke execute on function public.request_refund(uuid, text) from public, anon;
grant execute on function public.request_refund(uuid, text) to authenticated;

-- ── what the business has to collect and to pay back ────────────────────────────────────────────────────────────────

-- restates 0830
create or replace function public.business_receivable_rows(p_workspace_id uuid)
 RETURNS TABLE(id uuid, number text, issued_at timestamp with time zone, due_on date, member_id uuid, member_name text, currency text, total_cents bigint, still_due_cents bigint, awaiting_cents bigint, bucket text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
as $fn$
  with claimed as materialized (
    select distinct o.invoice_id from public.open_claim_invoices(p_workspace_id) o
  ), base as (
    select i.id, i.number, i.issued_at,
           (select max(mat.due_on) from public.invoice_maturities mat
             where mat.invoice_id = i.id) as due_on,
           i.member_id, i.member_name, i.currency, i.total_cents::bigint as total_cents,
           -- a credit note is listed while something is to be paid back on it and no payout stands
           case when i.total_cents < 0 and m.id is null
                then public.credit_note_refund_due_cents(i.id) else 0 end as refund_due,
           public.invoice_still_due_cents(i.id) as still_due,
           (coalesce((select sum(p.amount_cents) from public.invoice_match_payments p
                        join public.events e on e.id = p.event_id
                       where p.invoice_id = i.id and e.status = 'pending'), 0)
            + case when m.status = 'pending'
                    and not exists (select 1 from public.invoice_match_payments p
                                     where p.invoice_id = i.id and p.event_id = m.event_id)
                   then coalesce(m.paid_cents, 0) else 0 end)::bigint as awaiting,
           exists (select 1 from claimed c where c.invoice_id = i.id) as in_claim,
           public.invoice_payment_received(i.id) as received
      from public.invoices i
      left join lateral (
        select x.* from public.invoice_matches x
         where x.invoice_id = i.id order by x.matched_at desc limit 1
      ) m on true
     where i.workspace_id = p_workspace_id
       and i.voided_at is null and i.settled_by_invoice_id is null
  )
  select b.id, b.number, b.issued_at, b.due_on, b.member_id, b.member_name,
         b.currency, b.total_cents,
         case when b.total_cents < 0 then b.refund_due else b.still_due end::bigint,
         case when b.total_cents < 0 then 0 else b.awaiting end::bigint,
         case when b.total_cents < 0 then 'refund_due'
              when b.received then 'received_unmatched'
              when b.in_claim then 'declared'
              when b.still_due > 0 then 'to_collect'
              else 'awaiting' end
    from base b
   where (b.total_cents < 0 and b.refund_due > 0)
      or (b.total_cents >= 0 and (b.still_due > 0 or b.awaiting > 0));
$fn$;
revoke execute on function public.business_receivable_rows(uuid) from public, anon, authenticated;

-- ── the reminders ───────────────────────────────────────────────────────────────────────────────────────────────────

-- A payment that awaits its approval holds the reminders and leaves the balance as it is, which is why the collectible
-- amount is not the amount due above.
-- restates 0331: 11 of 104 lines change
create or replace function public.invoice_dunning_state_core(p_invoice_id uuid, p_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
as $fn$
declare
  v_inv public.invoices;
  v_mat public.invoice_maturities;
  v_match public.invoice_matches;
  v_rules jsonb;
  v_tz text;
  v_levels int;
  v_between int;
  v_today date;
  v_credits int;
  v_foreign int;
  v_refunded int;
  v_confirmed int := 0;
  v_pending int := 0;
  v_written_off boolean := false;
  v_collectible int;
  v_count int;
  v_last timestamptz;
  v_hold text;
  v_level int;
  v_phase text;
begin
  select * into v_inv from public.invoices where id = p_invoice_id;
  if v_inv.id is null then raise exception 'unknown invoice' using errcode = 'DKN04'; end if;
  select * into v_mat from public.invoice_maturities where invoice_id = p_invoice_id;
  select * into v_match from public.invoice_matches where invoice_id = p_invoice_id;
  select coalesce(w.dunning_rules, '{}'::jsonb), coalesce(nullif(w.timezone, ''), 'UTC')
    into v_rules, v_tz from public.workspaces w where w.id = v_inv.workspace_id;
  v_levels := least(greatest(coalesce((v_rules ->> 'levels')::int, 3), 1), 9);
  v_between := least(greatest(coalesce((v_rules ->> 'between_days')::int, 14), 1), 365);
  v_today := (p_at at time zone v_tz)::date;

  select coalesce(sum(-c.total_cents) filter (where c.currency = v_inv.currency), 0)::int,
         count(*) filter (where c.currency <> v_inv.currency)::int,
         -- what was paid back on a credit note no longer lowers the invoice
         coalesce(sum(abs(m.paid_cents)) filter (where c.currency = v_inv.currency), 0)::int
    into v_credits, v_foreign, v_refunded
    from public.invoices c
    left join public.invoice_matches m
           on m.invoice_id = c.id and m.resolution = 'refunded' and m.status = 'confirmed'
   where c.workspace_id = v_inv.workspace_id and c.credit_of_invoice_id = v_inv.id
     and c.total_cents < 0 and c.voided_at is null and c.settled_by_invoice_id is null;

  if v_match.id is not null then
    if v_match.status = 'confirmed' then
      v_confirmed := v_match.paid_cents;
      v_written_off := v_match.writeoff_at is not null;
    else
      v_pending := v_match.paid_cents;
    end if;
  end if;
  v_collectible := case
    when v_inv.voided_at is not null or v_inv.settled_by_invoice_id is not null or v_written_off then 0
    when v_match.resolution in ('exact', 'over_forced', 'over_credit_note', 'refunded')
         and v_match.status = 'confirmed' then 0
    else greatest(v_inv.total_cents - v_confirmed - v_credits + v_refunded, 0) end;

  select count(*), max(sent_at) into v_count, v_last
    from public.invoice_reminders r where r.invoice_id = p_invoice_id;

  select h.reason into v_hold from public.invoice_dunning_holds h
   where h.invoice_id = p_invoice_id and h.released_at is null;
  v_hold := coalesce(v_hold,
              case when v_foreign > 0 then 'mixed_currency'
                   when v_pending > 0 then 'pending_payment' end);

  v_phase := case
    when v_collectible = 0 then 'settled'
    when v_mat.due_on is null then 'unknown_maturity'
    when v_today < v_mat.due_on then 'pre_due'
    else 'overdue' end;

  v_level := case
    when v_phase <> 'overdue' or v_hold is not null or v_count >= v_levels then null
    when v_count = 0 then 1
    when v_today >= ((v_last at time zone v_tz)::date + v_between) then v_count + 1
    else null end;

  return jsonb_build_object(
    'invoice_id', v_inv.id,
    'currency', v_inv.currency,
    'total_cents', v_inv.total_cents,
    'confirmed_cents', v_confirmed,
    'credited_cents', v_credits,
    'pending_cents', v_pending,
    'written_off', v_written_off,
    'collectible_cents', v_collectible,
    'due_on', v_mat.due_on,
    'maturity_basis', coalesce(v_mat.basis, 'unknown'),
    'maturity_evidence', v_mat.evidence,
    'phase', v_phase,
    'hold', v_hold,
    'reminders_sent', v_count,
    'levels', v_levels,
    'level_due', v_level,
    'days_overdue', case when v_phase = 'overdue' then v_today - v_mat.due_on end,
    'automatic_allowed', v_level is not null and v_mat.basis = 'document_term');
end $fn$;
revoke execute on function public.invoice_dunning_state_core(uuid, timestamptz) from public, anon, authenticated;

-- ── late money of a deposit or a place whose time ran out ───────────────────────────────────────────────────────────

-- restates 1186
create or replace function public.session_deposits_on_capture()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
as $fn$
declare
  v_i record;
  v_left bigint := new.amount_cents;
  v_share bigint;
begin
  -- the payment is shared over the invoices it claimed in the order a claim applies them (apply_payment_claim), each
  -- taking at most what it still owes: a lapsed deposit's late money is its own share, never the whole payment
  for v_i in select i.id, x.lapsed,
                    -- a lapsed deposit is credited in full and owes nothing any more: its late money is still what was
                    -- asked for it, less what was paid
                    case when x.lapsed
                         then i.total_cents - coalesce((select m.paid_cents from public.invoice_matches m where m.invoice_id = i.id), 0)
                         else public.invoice_still_due_cents(i.id) end as due
               from public.invoices i
               cross join lateral (select exists (select 1 from public.session_deposits d
                                                   where d.invoice_id = i.id and d.state = 'lapsed') as lapsed) x
              where i.id = any (new.claimed_invoice_ids) order by i.issued_at nulls last, i.number, i.id
  loop
    v_share := greatest(least(coalesce(v_i.due, 0), v_left), 0);
    v_left := v_left - v_share;
    if v_i.lapsed then
      perform public.session_deposit_late((select d.id from public.session_deposits d where d.invoice_id = v_i.id for update),
                                          'payment', new.id, v_share, new.ledger_entry_id);
    end if;
  end loop;
  return null;
end;
$fn$;
revoke execute on function public.session_deposits_on_capture() from public, anon, authenticated;

-- restates 1236
create or replace function public.session_place_purchases_on_capture()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
as $fn$
declare
  v_i record;
  v_left bigint := new.amount_cents;
  v_share bigint;
begin
  -- shared over the invoices it claimed in the order a claim applies them, each taking at most what it still owes: a
  -- lapsed purchase's late money is its own share, never the whole payment
  for v_i in select i.id, x.lapsed,
                    -- a lapsed purchase is credited in full and owes nothing any more: its late money is still what was
                    -- asked for it, less what was paid
                    case when x.lapsed
                         then i.total_cents - coalesce((select m.paid_cents from public.invoice_matches m where m.invoice_id = i.id), 0)
                         else public.invoice_still_due_cents(i.id) end as due
               from public.invoices i
               cross join lateral (select exists (select 1 from public.session_place_purchases d
                                                   where d.invoice_id = i.id and d.state = 'lapsed') as lapsed) x
              where i.id = any (new.claimed_invoice_ids) order by i.issued_at nulls last, i.number, i.id
  loop
    v_share := greatest(least(coalesce(v_i.due, 0), v_left), 0);
    v_left := v_left - v_share;
    if v_i.lapsed then
      perform public.session_place_purchase_late(
        (select d.id from public.session_place_purchases d where d.invoice_id = v_i.id for update),
        'payment', new.id, v_share, new.ledger_entry_id);
    end if;
  end loop;
  return null;
end;
$fn$;
revoke execute on function public.session_place_purchases_on_capture() from public, anon, authenticated;

-- ── three functions changed at one line ─────────────────────────────────────────────────────────────────────────────

-- p_def with the one place that reads p_old written as p_new; null unless there is exactly one.
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- the customer figures lower a sale by the credit notes that credit it
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.kpi_customer_quality(uuid, text, text)'::regprocedure),
    $o$c.replaces_invoice_id = e.id$o$,
    $n$c.credit_of_invoice_id = e.id$n$);
  if v_def is null then
    raise exception '1299: the anchor of kpi_customer_quality is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- a part paid from an account credit is money that was recorded when it came in
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.workspace_recorded_payments_v1(uuid, date, date, jsonb, int)'::regprocedure),
    $o$where mp.workspace_id = p_workspace_id$o$,
    $n$where mp.workspace_id = p_workspace_id
         and le.category is distinct from 'adjustment'$n$);
  if v_def is null then
    raise exception '1299: the anchor of workspace_recorded_payments_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- a claim is offset against the amount the match below measures
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.offset_member_claim_v1(uuid, uuid, uuid, bigint, int, uuid, text)'::regprocedure),
    $o$v_due := i.total_cents - coalesce(v_match.paid_cents, 0);$o$,
    $n$v_due := public.invoice_still_due_cents(i.id);$n$);
  if v_def is null then
    raise exception '1299: the anchor of offset_member_claim_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1299);
