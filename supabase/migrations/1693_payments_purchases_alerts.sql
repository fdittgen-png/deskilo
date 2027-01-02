-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one more column written by two functions, more keys in two answers, one new read; an app of the last release reads none of them)
--
-- Payments, purchases and their messages say what is so.
--
--   1. A credit kept for a customer from a payment above an invoice, and a payment at the till of an invoice, wrote an English
--      sentence into the account. They now write beside it what it says, as facts (text_facts, 0738): which invoice, which
--      receipt, which note. An app says it in the language of its reader. The stored sentence stays as it was, and entries of
--      before are not touched: an app recognises their sentence.
--   2. The activity of an account called an invoice issued for ever. Its answer carries still_due_cents and paid_in_full
--      beside it: what is left of an issued invoice, as invoice_balance() says it, a payment that waits for its approval
--      being no payment yet. Both are null for a credit note, a cancelled or a regrouped invoice, a payment and a use of a
--      place. Asked for the documents of one page only.
--   3. A payment recorded for an invoice that stayed open was told to nobody, though its outcome said why. A new read lists
--      such payments with their reason for whoever may match payments, as long as the invoice waits.
--   4. The bank's movements say who of the business recorded their payment: nobody for a payment the customer declared,
--      nobody whose profile is closed.
--
-- No stored row changes. Whoever may match payments could read these payments and invoices before, one by one; whoever reads
-- the movements of the bank now also reads the name of a colleague who recorded a payment, as they do beside a cost.

-- ---- 1. the credit that is kept, and the payment at the till ----

-- restates 1299: 4 of 190 lines change
create or replace function public.match_invoice_part(p_actor members, p_invoice_id uuid, p_payment_ledger_id uuid, p_resolution text, p_note text DEFAULT ''::text, p_amount_cents integer DEFAULT NULL::integer, p_claim_source uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    when 'settled' then
      perform public.refuse('DKI04', '{"reason": "settled"}'::jsonb || public.invoice_collective_json(p_invoice_id), 'invoice is settled');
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
      and public.member_same_person(member_id, v_invoice.member_id)
      and kind = 'credit' and category in ('payment', 'adjustment')
    for update;
  if v_payment.id is null then raise exception 'unknown payment' using errcode = 'DKB02'; end if;
  perform public.refuse_waiting_match_credit(p_payment_ledger_id);
  -- A credit already BAKED into an issued invoice (negative line at
  -- derivation) was spent there — it cannot settle a second document.
  if exists (
    select 1 from public.invoices i
    where v_payment.allocation_mode = 'legacy' and i.member_id = v_payment.member_id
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

  v_has_policy := exists (
    select 1 from public.validation_policies vp
    where vp.workspace_id = v_invoice.workspace_id
      and (vp.event_type = 'invoice_payment' or vp.event_type is null));

  if p_resolution = 'over_credit_note' then
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents,
       description, text_facts, period, allocation_mode)
    values
      (v_invoice.workspace_id, v_invoice.member_id, 'credit',
       'adjustment', v_paid - v_due,
       'Credit note ' || v_invoice.number
         || case when v_note = '' then '' else ' — ' || v_note end,
       -- the same said as facts: whoever reads it reads it in their own language
       jsonb_build_object('kind', 'credit_kept', 'version', 1, 'values',
         jsonb_strip_nulls(jsonb_build_object('number', v_invoice.number, 'note', nullif(v_note, '')))),
       to_char(public.workspace_today(v_invoice.workspace_id), 'YYYY-MM'),
       -- a credit that waits is assigned by a person: no month deducts it by itself
       case when v_has_policy then 'explicit' else v_payment.allocation_mode end)
    returning id into v_credit_id;
  end if;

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
     case when v_has_policy then null else public.business_now(v_invoice.workspace_id) end)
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
            matched_at = public.business_now(v_invoice.workspace_id),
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
$function$;
revoke execute on function public.match_invoice_part(public.members, uuid, uuid, text, text, integer, uuid)
  from public, anon, authenticated;

-- restates 1171: 3 of 135 lines change
create or replace function public.counter_invoice_payment_v1(p_workspace_id uuid, p_request_id uuid, p_till_session_id uuid, p_invoice_id uuid, p_amount_minor bigint, p_tenders jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_actor public.members;
  v_digest text;
  v_done jsonb;
  v_sess public.counter_till_sessions;
  v_op public.counter_country_operations;
  v_inv public.invoices;
  v_currency text;
  v_due bigint;
  v_blocker text;
  v_number text;
  v_today date;
  v_ledger uuid;
  v_event uuid;
  v_receipt uuid;
  v_frozen jsonb;
  v_t jsonb;
  v_part int := 0;
  v_left bigint;
  v_tse public.counter_tse_transactions;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or p_invoice_id is null or p_amount_minor is null or p_amount_minor <= 0 then
    perform public.refuse('DKL02', '{"reason": "invoice_payment_shape"}'::jsonb,
      'a payment of an invoice is made with a request id, the invoice and an amount');
  end if;
  v_digest := md5(p_invoice_id::text || '|' || coalesce(p_till_session_id::text, '') || '|' || p_amount_minor::text || '|'
                  || coalesce(p_tenders::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_invoice_payment', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  -- the country first: nothing is numbered and nothing is taken where it is not supported
  v_op := public.counter_require_operation(p_workspace_id, 'settle_invoice');
  perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  -- a journalled business writes the payment as an entry of its own kind, outside the sales totals
  v_sess := public.counter_payment_session(p_workspace_id, p_till_session_id);
  -- a till that may not sell takes no money for an invoice either: its evidence, and the limit of a TSE outage
  perform public.counter_commissioning_require(p_workspace_id, v_sess.till_id, v_sess.app_release, 'settle_invoice');
  perform public.counter_tse_outage_require(p_workspace_id, v_sess.till_id);
  select * into v_inv from public.invoices i where i.id = p_invoice_id for update;
  if v_inv.id is null or v_inv.workspace_id <> p_workspace_id then
    raise exception 'this invoice is not one of this business' using errcode = 'DKL20';
  end if;
  if v_inv.voided_at is not null or v_inv.settled_by_invoice_id is not null then
    raise exception 'this invoice is cancelled or settled by another' using errcode = 'DKL21',
      detail = case when v_inv.voided_at is not null then 'voided' else 'settled' end;
  end if;
  select upper(w.currency_code) into v_currency from public.workspaces w where w.id = p_workspace_id;
  if upper(v_inv.currency) is distinct from v_currency then
    raise exception 'this invoice is in another currency' using errcode = 'DKL22';
  end if;
  v_blocker := public.invoice_match_blocker(p_invoice_id);
  v_due := public.invoice_still_due_cents(p_invoice_id);
  if v_blocker in ('matched', 'nothing_due') or v_due <= 0 then
    raise exception 'nothing is due on this invoice' using errcode = 'DKL18';
  end if;
  if p_amount_minor > v_due then
    raise exception 'the amount is more than what is due' using errcode = 'DKL19',
      detail = jsonb_build_object('due_minor', v_due)::text;
  end if;
  perform public.counter_payment_tenders(p_tenders, p_amount_minor);

  -- #5016 -- under Germany's register obligation the payment is signed by the TSE first: a receipt settling a
  -- receivable (Forderungsauflösung), the amount per payment type, the whole amount under the VAT rate NULL
  if public.counter_tse_required(p_workspace_id) then
    v_tse := public.counter_tse_transfer_signed(p_workspace_id, p_request_id, v_sess.till_id,
      public.counter_tse_transfer_data(
        (select jsonb_object_agg(g.kind, g.total) from (
           select case when t ->> 'kind' = 'cash' then 'CASH' else 'NON_CASH' end kind, sum((t ->> 'amount_minor')::bigint)::bigint total
             from jsonb_array_elements(p_tenders) t group by 1) g), v_currency) || '{"receipt_type": "RECEIPT"}'::jsonb);
  end if;

  -- everything is accepted: now the number, the credit and its part of the invoice
  v_number := public.next_document_number(p_workspace_id, 'receipt');
  v_today := public.workspace_today(p_workspace_id);
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on,
                                     allocation_mode, text_facts)
  values (p_workspace_id, v_inv.member_id, 'credit', 'payment', p_amount_minor::int,
          'Till payment ' || v_number || ' of invoice ' || coalesce(v_inv.number, ''), to_char(v_today, 'YYYY-MM'), v_today,
          'explicit', jsonb_build_object('kind', 'till_payment', 'version', 1, 'values',
            jsonb_build_object('number', v_number, 'invoice', coalesce(v_inv.number, ''))))
  returning id into v_ledger;
  select * into v_actor from public.members m where m.id = v_me and m.user_id = auth.uid();
  perform public.match_invoice_part(v_actor, p_invoice_id, v_ledger,
    case when p_amount_minor = v_due then 'exact' else 'under_accepted' end, 'Till payment ' || v_number, p_amount_minor::int);
  select jr.event_id into v_event from public.invoice_match_payments jr where jr.payment_ledger_id = v_ledger;
  -- cash in the drawer of an open session (counted at its close) is confirmed at once, as the cashier's decision; any
  -- other tender, a till without sessions, or a cashier paying their own invoice waits for the business's validation
  if v_sess.id is not null and v_inv.member_id <> v_me
     and not exists (select 1 from jsonb_array_elements(p_tenders) t where t ->> 'kind' <> 'cash') then
    perform public.counter_invoice_part_confirm(v_event, v_me);
  end if;
  v_left := public.invoice_still_due_cents(p_invoice_id);

  v_frozen := jsonb_build_object(
    'version', 1, 'kind', 'payment', 'number', v_number, 'currency', v_currency, 'issued_at', public.business_now(p_workspace_id), 'tax_point', v_today,
    'source', jsonb_build_object('kind', 'invoice', 'ref', v_inv.id),
    'settles', jsonb_build_object('invoice_id', v_inv.id, 'invoice_number', v_inv.number, 'due_before_minor', v_due::text,
                                  'paid_minor', p_amount_minor::text, 'due_after_minor', v_left::text, 'ledger_id', v_ledger,
                                  'event_id', v_event),
    'totals', jsonb_build_object('total_minor', p_amount_minor::text, 'tax_minor', '0'),
    'financial_subject_id', v_inv.member_id,
    'operation', jsonb_build_object('country', v_op.country_code, 'operation', v_op.operation, 'regime', v_op.regime,
      'specification', v_op.specification, 'specification_version', v_op.specification_version,
      'effective_from', v_op.effective_from, 'adapter', v_op.adapter, 'confirmed', v_op.confirmed),
    'corrects', null);
  if v_tse.id is not null then
    v_frozen := v_frozen || jsonb_build_object('tse', public.counter_tse_block(v_tse));
  end if;
  insert into public.counter_receipts (workspace_id, state, kind, currency, financial_subject_id, source_kind, source_ref, number,
                                       frozen, total_minor, tax_minor, operation_id, fiscal_assumption, created_by_member_id,
                                       finalized_by_member_id, finalized_at, till_session_id)
  values (p_workspace_id, 'finalized', 'payment', v_currency, v_inv.member_id, 'invoice', v_inv.id::text, v_number,
          v_frozen, p_amount_minor, 0, v_op.id, v_op.regime, v_me, v_me, public.business_now(p_workspace_id), v_sess.id)
  returning id into v_receipt;
  for v_t in select value from jsonb_array_elements(p_tenders) loop
    v_part := v_part + 1;
    insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, resolved_at,
                                        recorded_by_member_id, cash_given_minor, change_minor)
    values (p_workspace_id, v_receipt, v_part, v_t ->> 'kind', (v_t ->> 'amount_minor')::bigint, 'accepted', p_request_id, public.business_now(p_workspace_id), v_me,
            (v_t ->> 'cash_given_minor')::bigint, (v_t ->> 'cash_given_minor')::bigint - (v_t ->> 'amount_minor')::bigint);
  end loop;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_invoice_payment', v_digest, jsonb_build_object(
    'receipt_id', v_receipt, 'number', v_number, 'currency', v_currency, 'invoice_id', v_inv.id,
    'paid_minor', p_amount_minor::text, 'due_after_minor', v_left::text, 'replayed', false));
end
$function$;
revoke execute on function public.counter_invoice_payment_v1(uuid, uuid, uuid, uuid, bigint, jsonb) from public, anon;
grant execute on function public.counter_invoice_payment_v1(uuid, uuid, uuid, uuid, bigint, jsonb) to authenticated;

-- ---- 2. the activity of an account says what is left of an invoice ----

-- restates 0911: the page is asked what is left of each of its documents, beside what it said
create or replace function public.my_financial_activity_v2(p_kind text, p_before_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_before_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null then raise exception 'not authenticated' using errcode = '42501'; end if;
  if p_kind is null or p_kind not in ('invoices','payments','usage') then
    raise exception 'invalid activity kind' using errcode = '22023';
  end if;
  if (p_before_at is null)<>(p_before_id is null) then
    raise exception 'invalid cursor' using errcode = '22023';
  end if;
  return coalesce((select jsonb_agg(page order by page.occurred_at desc,page.id desc) from (
    -- only the documents of this page are asked what is left of them
    select listed.*, left_of.still_due_cents, left_of.paid_in_full from (
    select activity.* from (
      select i.id,i.workspace_id,w.name as workspace_name,i.issued_at as occurred_at,
        i.number as reference,i.title as description,i.total_cents as amount_cents,i.currency,
        null::integer as minutes,
        case when i.voided_at is not null then 'voided'
          when i.settled_by_invoice_id is not null then 'regrouped' else 'issued' end as status,
        i.member_id as financial_subject_id, i.credit_of_invoice_id is not null as credits_invoice
      from public.invoices i join public.members m on m.id=i.member_id
        join public.workspaces w on w.id=i.workspace_id
      where p_kind='invoices' and m.id in (select public.my_finance_subjects())
      union all
      select l.id,l.workspace_id,w.name,l.created_at,''::text,l.description,l.amount_cents,w.currency_code,
        null::integer,'confirmed'::text,l.member_id,null::boolean
      from public.ledger_entries l join public.members m on m.id=l.member_id
        join public.workspaces w on w.id=l.workspace_id
      where p_kind='payments' and m.id in (select public.my_finance_subjects()) and l.category='payment' and l.kind='credit'
      union all
      -- Captures appear exactly once, through the settled ledger credit above;
      -- #3925: a reversed one is listed beside it, as the provider reversed it.
      select p.id,p.workspace_id,w.name,coalesce(p.reversed_at,p.created_at),p.reference,p.provider,
        p.amount_cents,p.currency,null::integer,p.status,p.member_id,null::boolean
      from public.payment_intents p join public.members m on m.id=p.member_id
        join public.workspaces w on w.id=p.workspace_id
      where p_kind='payments' and m.id in (select public.my_finance_subjects()) and p.status in ('created','failed','reversed')
      union all
      select u.id,u.workspace_id,w.name,u.reserved_from,''::text,u.space_label,null::integer,w.currency_code,
        u.counted_minutes,u.basis,u.member_id,null::boolean
      from public.usage_records u join public.members m on m.id=u.member_id
        join public.workspaces w on w.id=u.workspace_id
      where p_kind='usage' and m.user_id=auth.uid()
    ) activity
    where p_before_at is null or (activity.occurred_at,activity.id)<(p_before_at,p_before_id)
    order by activity.occurred_at desc,activity.id desc limit 50
    ) listed
    left join lateral (
      -- a payment that waits for its approval has paid nothing yet
      select b.to_collect + b.waiting as still_due_cents,
             b.to_collect + b.waiting = 0 and b.given_up = 0 and b.paid > 0 as paid_in_full
        from public.invoice_balance(listed.id) b
    ) left_of on p_kind = 'invoices' and listed.status = 'issued' and not listed.credits_invoice and listed.amount_cents >= 0
  ) page),'[]'::jsonb);
end;
$function$;
revoke execute on function public.my_financial_activity_v2(text, timestamptz, uuid) from public, anon;
grant execute on function public.my_financial_activity_v2(text, timestamptz, uuid) to authenticated;

-- ---- 3. a payment that left an invoice open ----

-- The payments recorded for an invoice that stayed open beside them, for whoever may match payments: a declared one and one
-- made online, each with the reason its claim kept (claim_outcome, left_out). The invoice is asked how it stands, so a row
-- goes by itself once the invoice is matched, paid another way, regrouped or cancelled. The database's own words of an
-- error (left_out, words) are never answered.
create or replace function public.payments_left_open_v1(p_workspace_id uuid)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  if not coalesce(public.has_permission(p_workspace_id, 'issueInvoices'), false) then
    raise exception 'you may not match payments' using errcode = '42501';
  end if;
  return coalesce((
    with claimed as (
      select 'declared'::text as way, l.id as ledger_id, l.member_id, l.amount_cents, l.occurred_on, l.created_at,
             coalesce(e.payload ->> 'currency', w.currency_code) as currency, e.payload -> 'claim_outcome' -> 'left_out' as left_out
        from public.events e
        join public.workspaces w on w.id = e.workspace_id
        join public.ledger_entries l on l.event_id = e.id and l.kind = 'credit' and l.category = 'payment'
       where e.workspace_id = p_workspace_id and e.type = 'payment' and e.status = 'confirmed'
         and jsonb_typeof(e.payload -> 'claim_outcome' -> 'left_out') = 'array'
      union all
      -- a payment the provider took back left no money beside the invoice
      select 'online', l.id, l.member_id, l.amount_cents, l.occurred_on, l.created_at, pi.currency, pi.claim_outcome -> 'left_out'
        from public.payment_intents pi
        join public.ledger_entries l on l.id = pi.ledger_entry_id
       where pi.workspace_id = p_workspace_id and pi.status = 'captured'
         and jsonb_typeof(pi.claim_outcome -> 'left_out') = 'array'
    )
    select jsonb_agg(jsonb_build_object(
             'invoice_id', i.id, 'number', i.number, 'customer', i.member_name,
             'payment_id', c.ledger_id, 'payer_member_id', c.member_id, 'way', c.way, 'reason', x ->> 'reason',
             'amount_cents', c.amount_cents, 'left_cents', public.payment_left_cents(c.ledger_id), 'currency', c.currency,
             'paid_on', coalesce(c.occurred_on, public.book_local_day(p_workspace_id, c.created_at)))
             order by c.created_at, i.number, c.ledger_id)
      from claimed c
     cross join lateral jsonb_array_elements(c.left_out) x
      join public.invoices i on i.id = (x ->> 'invoice_id')::uuid and i.workspace_id = p_workspace_id
     where public.invoice_match_blocker(i.id) is null
       -- matched by hand with a part since: the payment did reach the invoice
       and not exists (select 1 from public.invoice_match_payments p where p.invoice_id = i.id and p.payment_ledger_id = c.ledger_id)
  ), '[]'::jsonb);
end;
$function$;
revoke execute on function public.payments_left_open_v1(uuid) from public, anon;
grant execute on function public.payments_left_open_v1(uuid) to authenticated;

-- ---- 4. who recorded the payment of a bank movement ----

-- The name of the person of the business who recorded the payment of the movement [l]: who entered the payment for the
-- customer, or who took it from the movement. Null for a payment the customer declared, for a movement without a payment
-- and for somebody whose profile is closed. Asked only by the read of the movements, which has checked its reader.
create or replace function public.bank_line_recorded_by_name(l public.bank_statement_lines)
 returns text
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select string_agg(distinct named.name, ', ')
    from (
      select case when e.id is null then coalesce(c.actor_member_id, r.actor_member_id, l.matched_by_member_id)
                  when not coalesce(public.member_same_person(e.actor_member_id, le.member_id), false) then e.actor_member_id end as member_id
        from public.bank_line_receipts_of(l) got
        join public.ledger_entries le on le.id = got.ledger_id and le.kind = 'credit' and le.category = 'payment'
        left join public.events e on e.id = le.event_id
        left join public.bank_line_customer_payments c on c.line_id = l.id and c.payment_ledger_id = le.id
        left join public.bank_line_receipts r on r.line_id = l.id and r.payment_ledger_id = le.id
       where l.amount_cents > 0
    ) who
   cross join lateral (select nullif(public.bank_line_by_name(who.member_id), '') as name) named
   where who.member_id is not null and not public.member_profile_closed(who.member_id);
$function$;
revoke execute on function public.bank_line_recorded_by_name(public.bank_statement_lines) from public, anon, authenticated;

-- restates 1387: 2 of 304 lines added
create or replace function public.bank_statement_lines_v1(p_statement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sees_payments boolean;
  v_pays_bills boolean;
  v_takes_payouts boolean;
  v_reads_bills boolean;
  v_ws uuid;
  v_expects boolean;
  v_opens_bills boolean;
  v_deposits jsonb;
  v_cards jsonb;
  v_back int;
  v_recorded jsonb := '[]'::jsonb;
  v_fee_bills jsonb := '[]'::jsonb;
  v_paid_back int;
begin
  select s.workspace_id into v_ws from public.bank_statements s where s.id = p_statement_id;
  -- An unknown statement reads as one the caller may not read: the guard turns
  -- a null space away with 42501, so a uuid tells nobody whether it exists.
  perform public.bank_import_actor(v_ws, 'read');
  -- The payments reported as made are read by those who read them
  -- anywhere (outgoing_payments_select): the finances or their recorder.
  v_sees_payments := public.is_owner_of(v_ws)
    or public.has_permission(v_ws, 'viewFinances')
    or public.has_permission(v_ws, 'recordOutgoingPayments');
  -- #5136 L5: the bills a movement out could pay, for the person who may pay them.
  v_pays_bills := public.is_owner_of(v_ws) or public.has_permission(v_ws, 'recordOutgoingPayments');
  -- #5136 L6: the payouts money in could be the arrival of, for the person who may say so.
  v_takes_payouts := public.is_owner_of(v_ws) or public.has_permission(v_ws, 'issueInvoices');
  -- #5201: the bill recorded from a debit, for who reads the payments, pays bills or manages purchases.
  v_reads_bills := v_sees_payments or v_pays_bills or public.has_permission(v_ws, 'managePurchases');
  -- #5203: what a contract expects, for the person who may match a bill to it, under the match's own gate.
  v_deposits := public.till_deposits_open(v_ws);
  -- the card days its movements could pay: no day outside is read
  if public.has_permission(v_ws, 'issueInvoices') then
    v_back := (public.setting_value(v_ws, 'bank.card_days_offered') #>> '{}')::int;
    select public.till_cards_open(v_ws, min(greatest(x.booking_date, x.value_date)) - v_back, max(greatest(x.booking_date, x.value_date)))
      into v_cards from public.bank_statement_lines x where x.statement_id = p_statement_id and x.amount_cents > 0;
  end if;
  -- the payments recorded by hand its movements could pay out, and the bills their fees could stand in
  if public.has_permission(v_ws, 'issueInvoices') then
    v_paid_back := (public.setting_value(v_ws, 'bank.match_window_days') #>> '{}')::int;
    select public.recorded_payments_open(v_ws, d.first - v_paid_back, d.last), public.fee_bills_open(v_ws, d.first - v_paid_back, d.last + v_paid_back)
      into v_recorded, v_fee_bills
      from (select min(greatest(x.booking_date, x.value_date)) as first, max(greatest(x.booking_date, x.value_date)) as last
              from public.bank_statement_lines x where x.statement_id = p_statement_id and x.amount_cents > 0) d;
  end if;
  v_opens_bills := public.is_owner_of(v_ws) or public.has_permission(v_ws, 'viewFinances')
    or public.has_permission(v_ws, 'managePurchases');
  v_expects := public.has_permission(v_ws, 'managePurchases')
    and public.feature_effective(v_ws, 'purchases')
    and (public.feature_effective(v_ws, 'premisesLease') or public.feature_effective(v_ws, 'externalRooms')
         or public.feature_effective(v_ws, 'scheduledExpenses'));
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', l.id, 'position', l.position, 'booking_date', l.booking_date,
      'value_date', l.value_date, 'amount_cents', l.amount_cents, 'currency', l.currency,
      'transaction_id', l.transaction_id, 'counterparty_name', l.counterparty_name,
      'counterparty_iban', l.counterparty_iban, 'reference', l.reference,
      'end_to_end_id', l.end_to_end_id, 'remittance', l.remittance,
      'kind', l.kind,
      'status', public.bank_line_status(l),
      -- the costs and the income booked from the movement, and why an open one waits
      'entries', public.bank_line_entries_json(l.id),
      'to_clarify', public.bank_line_to_clarify(l),
      'resembles_line_id', l.resembles_line_id,
      'invoice_id', l.invoice_id,
      'invoice_number', (select i.number from public.invoices i where i.id = l.invoice_id),
      -- #5136 L3: whose payment a line that names no invoice is.
      'payment_member_id', case when l.invoice_id is null then
          (select c.member_id from public.bank_line_customer_payments c
            where c.line_id = l.id and c.payment_ledger_id = l.payment_ledger_id) end,
      'payment_member_name', case when l.invoice_id is null and l.payment_ledger_id is not null then
          (select coalesce(nullif(m.managed_name, ''),
                           (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id and not public.member_profile_closed(m.id)), '')
             from public.bank_line_customer_payments c join public.members m on m.id = c.member_id
            where c.line_id = l.id and c.payment_ledger_id = l.payment_ledger_id) end,
      -- #5136 L5: whether the payment a movement out reconciles pays a supplier's bill.
      -- #5136 L8: the kind and the note of a line set aside.
      'set_aside', case when l.state = 'set_aside' then
          (select jsonb_build_object('kind', c.kind, 'note', c.note)
             from public.bank_line_closures c where c.id = l.closure_id) end,
      -- #5136 L6: the payout whose arrival the line is.
      'payout', case when l.payout_id is not null then
          (select jsonb_build_object('id', p.id, 'provider', p.provider, 'reference', p.payout_id,
                                     'amount_cents', p.amount_cents, 'arrival_date', p.arrival_date)
             from public.provider_payouts p where p.id = l.payout_id) end,
      -- #5136 L6: the payouts of the line's currency and amount that arrived by no line yet, nearest day first.
      'payout_candidates', case
        when l.amount_cents > 0 and l.state = 'open' and l.payment_ledger_id is null and v_takes_payouts then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', p.id, 'provider', p.provider, 'reference', p.payout_id,
                     'amount_cents', p.amount_cents, 'arrival_date', p.arrival_date)
                     order by abs(coalesce(p.arrival_date, l.value_date) - l.value_date), p.payout_id)
             from public.provider_payouts p
            where p.workspace_id = l.workspace_id and p.currency = l.currency
              and p.amount_cents = l.amount_cents and p.status not in ('failed', 'canceled')
              and not exists (select 1 from public.bank_statement_lines o where o.payout_id = p.id)), '[]'::jsonb)
        else '[]'::jsonb end,
      -- BK1 (#5213): the declared payment a line is attached to.
      'declared_payment', case when l.invoice_id is null and l.payment_ledger_id is not null then
          (select jsonb_build_object(
                    'id', le.id, 'member_id', le.member_id, 'amount_cents', le.amount_cents,
                    'payer', coalesce(nullif(m.managed_name, ''),
                                      (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id and not public.member_profile_closed(m.id)), ''),
                    'paid_on', coalesce(le.occurred_on, public.book_local_day(le.workspace_id, le.created_at)),
                    'invoice_numbers', coalesce((select jsonb_agg(i.number order by i.issued_at nulls last, i.number)
                                                   from public.invoice_match_payments imp
                                                   join public.invoices i on i.id = imp.invoice_id
                                                  where imp.payment_ledger_id = le.id), '[]'::jsonb))
             from public.bank_line_links k
             join public.ledger_entries le on le.id = k.payment_ledger_id
             join public.members m on m.id = le.member_id
            where k.line_id = l.id and k.kind = 'declared' and k.payment_ledger_id = l.payment_ledger_id
              and not exists (select 1 from public.bank_line_unlinks u where u.link_id = k.id)) end,
      -- BK1 (#5213): the payments customers declared and the business confirmed, of the line's amount in the
      -- business's currency, that no line holds and that were not moved, nearest day first; for the person who may
      -- attach them.
      'declared_candidates', coalesce(k.declared, '[]'::jsonb),
      -- BK1 (#5204): the credit notes refunded for the amount of a movement out still open, in its currency, that no
      -- movement paid back yet, nearest day first; for the person who may reconcile it.
      'refund_candidates', coalesce(k.refunds, '[]'::jsonb),
      -- the part of a credit note a movement out paid back, and what stays to pay back on that credit note
      'refund', case when l.amount_cents < 0 and l.invoice_id is not null then
          (select jsonb_build_object(
                    'refund_id', r.id, 'amount_cents', -l.amount_cents,
                    'refunded_on', public.book_local_day(l.workspace_id, coalesce(r.paid_at, x.matched_at)),
                    'left_cents', public.credit_note_refund_due_cents(l.invoice_id))
             from public.invoice_matches x
             left join public.credit_note_refunds r on r.id = l.refund_id
            where x.invoice_id = l.invoice_id) end,
      -- #5202: what is left of a movement out, and the payments it carries, first one first.
      'remaining_cents', case when l.amount_cents < 0 and (v_sees_payments or v_pays_bills)
                              then public.bank_line_left_cents(l) end,
      'payments', case when l.amount_cents < 0 and l.outgoing_payment_id is not null and v_sees_payments then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', p.id, 'amount_cents', p.amount_cents, 'reference', p.reference,
                     'payee', coalesce(
                        (select public.profile_full_name(pr) from public.members m
                           join public.profiles pr on pr.id = m.user_id and not public.member_profile_closed(m.id)
                          where m.id = p.payee_member_id),
                        (select su.name from public.suppliers su where su.id = p.payee_supplier_id), ''),
                     'bill_payment', exists (
                        select 1 from public.purchase_settlement_allocations a
                          join public.purchase_obligations o on o.id = a.obligation_id and o.workspace_id = a.workspace_id
                         where a.workspace_id = l.workspace_id and a.payment_id = p.id
                           and a.kind = 'payment' and o.creditor_kind = 'supplier'
                           and not exists (select 1 from public.purchase_settlement_allocations r
                                            where r.original_allocation_id = a.id)))
                     order by x.rank, x.at, p.id)
             from (select l.outgoing_payment_id as payment_id, 0 as rank, l.matched_at as at
                   union all
                   select b.outgoing_payment_id, 1, b.created_datetime
                     from public.bank_line_payments b where b.line_id = l.id) x
             join public.outgoing_payments p on p.id = x.payment_id), '[]'::jsonb)
        else '[]'::jsonb end,
      -- #5201: the live bill recorded from a movement out, its state, and its payable once approved.
      'line_bill', case when l.amount_cents < 0 and v_reads_bills then
          (select jsonb_build_object('purchase_id', pd.id, 'state', pd.state, 'reference', pd.original_reference,
                    'obligation_id', (select o.id from public.purchase_obligations o
                                       where o.workspace_id = pd.workspace_id and o.purchase_id = pd.id
                                         and o.creditor_kind = 'supplier'))
             from public.purchase_documents pd
            where pd.workspace_id = l.workspace_id and pd.source_bank_line_id = l.id
              and pd.state not in ('rejected', 'cancelled')) end,
      -- #5285: the line of another own account a transfer joins this one to.
      'paired_line', case when l.paired_line_id is not null then
          (select jsonb_build_object('id', o.id, 'statement_id', o.statement_id, 'value_date', o.value_date,
                    'amount_cents', o.amount_cents,
                    'account', coalesce((select a.name from public.bank_accounts a where a.id = o.bank_account_id),
                                        o.account))
             from public.bank_statement_lines o where o.id = l.paired_line_id) end,
      -- #5285: the lines of the business's other accounts that could be the other side of a transfer: the opposite
      -- amount in the same currency, value days within the matching window, the bank's transfers first, the nearest
      -- day next; for the person who may decide both sides.
      'pair_candidates', coalesce(k.pairs, '[]'::jsonb),
      -- #5286: the debits of the line's account a credit could bring back: of its amount and currency, not later
      -- than it, open, the nearest day first; for the person who may undo a payment out.
      'return_candidates', coalesce(k.returns, '[]'::jsonb),
      'bill_payment', l.outgoing_payment_id is not null and exists (
          select 1 from public.purchase_settlement_allocations a
            join public.purchase_obligations o on o.id = a.obligation_id and o.workspace_id = a.workspace_id
           where a.workspace_id = l.workspace_id and a.payment_id = l.outgoing_payment_id
             and a.kind = 'payment' and o.creditor_kind = 'supplier'
             and not exists (select 1 from public.purchase_settlement_allocations r
                              where r.original_allocation_id = a.id)),
      'outgoing_candidates', case
        when l.amount_cents < 0 and l.invoice_id is null and l.state = 'open'
             and public.bank_line_left_cents(l) > 0 and v_sees_payments then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', p.id, 'amount_cents', p.amount_cents, 'paid_on', p.reported_paid_on,
                     'reference', p.reference,
                     'payee', coalesce(
                        (select public.profile_full_name(pr) from public.members m
                           join public.profiles pr on pr.id = m.user_id and not public.member_profile_closed(m.id)
                          where m.id = p.payee_member_id),
                        (select su.name from public.suppliers su where su.id = p.payee_supplier_id), ''))
                     order by p.amount_cents = public.bank_line_left_cents(l) desc, p.reported_paid_on desc)
                     from public.outgoing_payments p
                    where p.workspace_id = l.workspace_id and p.state = 'reported' and not public.outgoing_payment_from_till(p.id)
                      and p.currency = l.currency and p.amount_cents <= public.bank_line_left_cents(l)), '[]'::jsonb)
        else '[]'::jsonb end,
      -- #5136 L5: the open bills of the line's currency of which at least the movement remains.
      'bill_candidates', case
        when l.amount_cents < 0 and l.invoice_id is null and l.state = 'open'
             and public.bank_line_left_cents(l) > 0 and v_pays_bills then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', b.id, 'revision', b.revision, 'supplier', b.supplier,
                     'reference', b.reference, 'due_on', b.due_on,
                     'amount_cents', b.amount_cents, 'remaining_cents', b.remaining_cents,
                     'iban_matches', b.iban_matches)
                     order by b.remaining_cents = public.bank_line_left_cents(l) desc, b.due_on nulls last, b.id)
             from (select o.id, o.revision, o.due_on, o.amount_cents,
                          coalesce(su.name, '') as supplier,
                          coalesce(pd.original_reference, '') as reference,
                          o.amount_cents - coalesce((select sum(a.amount_cents)
                                                       from public.purchase_settlement_allocations a
                                                      where a.workspace_id = o.workspace_id
                                                        and a.obligation_id = o.id), 0) as remaining_cents,
                          coalesce((select br.iban <> '' and br.iban = l.counterparty_iban
                                      from public.supplier_bank_revisions br
                                     where br.supplier_id = su.id and br.revision = su.bank_revision), false)
                            as iban_matches
                     from public.purchase_obligations o
                     join public.suppliers su on su.workspace_id = o.workspace_id and su.id = o.creditor_supplier_id
                     left join public.purchase_documents pd on pd.workspace_id = o.workspace_id and pd.id = o.purchase_id
                    where o.workspace_id = l.workspace_id and o.creditor_kind = 'supplier'
                      and o.state = 'open' and o.currency = l.currency) b
            where b.remaining_cents > 0), '[]'::jsonb)
        else '[]'::jsonb end,
      -- #5203: the occurrences a contract expects that an open debit which carries nothing could be: of a supplier
      -- the line names by its IBAN or its name, due within the matching window, matched to no bill yet. The debit's
      -- amount alone first, then summed with another of the same supplier, then the others with their difference.
      'expected_candidates', case
        when v_expects and l.amount_cents < 0 and l.state = 'open' and l.invoice_id is null
             and l.outgoing_payment_id is null
             and l.currency = (select upper(w.currency_code) from public.workspaces w where w.id = l.workspace_id)
             and not exists (select 1 from public.purchase_documents pd
                              where pd.workspace_id = l.workspace_id and pd.source_bank_line_id = l.id
                                and pd.state not in ('rejected', 'cancelled')) then
          coalesce((
            with c as (
              select o.id, o.due_on, o.amount_cents::bigint as amount_cents, s.supplier_id, su.name as supplier,
                     t.kind as term_kind, coalesce(nullif(t.label, ''), s.title) as label,
                     case when exists (select 1 from public.supplier_bank_revisions br
                                        where br.supplier_id = su.id and br.revision = su.bank_revision
                                          and br.iban <> '' and br.iban = l.counterparty_iban)
                          then 'iban' else 'name' end as named_by
                from public.expense_occurrences o
                join public.expense_schedules s on s.id = o.schedule_id and s.workspace_id = o.workspace_id
                join public.suppliers su on su.id = s.supplier_id and su.workspace_id = s.workspace_id
                left join public.lease_terms t on t.schedule_id = o.schedule_id
               where o.workspace_id = l.workspace_id and s.origin = 'workspace_contract' and o.status <> 'rejected'
                 and abs(o.due_on - l.value_date)
                     <= (public.setting_value(l.workspace_id, 'bank.match_window_days') #>> '{}')::int
                 and coalesce((select sum(x.allocated_cents) from public.purchase_commitment_matches x
                                where x.occurrence_id = o.id), 0) = 0
                 and public.bank_line_names_supplier(l, su.id)
            ), f as (
              select c.*, p.id as partner_id, p.due_on as partner_due_on, p.amount_cents as partner_cents,
                     p.term_kind as partner_kind, p.label as partner_label,
                     case when c.amount_cents = -l.amount_cents then 0 when p.id is not null then 1 else 2 end as rank
                from c
                left join lateral (
                  select c2.* from c c2
                   where c2.id <> c.id and c2.supplier_id = c.supplier_id and c.amount_cents <> -l.amount_cents
                     and c.amount_cents + c2.amount_cents = -l.amount_cents
                   order by abs(c2.due_on - c.due_on), c2.id
                   limit 1) p on true
            )
            select jsonb_agg(jsonb_build_object(
                     'occurrence_id', f.id, 'due_on', f.due_on, 'amount_cents', f.amount_cents,
                     'supplier_id', f.supplier_id, 'supplier', f.supplier,
                     'term_kind', f.term_kind, 'label', f.label, 'named_by', f.named_by,
                     'fit', case f.rank when 0 then 'exact' when 1 then 'sum' else 'differs' end,
                     'difference_cents', -l.amount_cents - f.amount_cents,
                     'partner', case when f.partner_id is not null then
                        jsonb_build_object('occurrence_id', f.partner_id, 'due_on', f.partner_due_on,
                                           'amount_cents', f.partner_cents, 'term_kind', f.partner_kind,
                                           'label', f.partner_label) end)
                     order by f.rank, abs(-l.amount_cents - f.amount_cents), abs(f.due_on - l.value_date), f.id)
              from f), '[]'::jsonb)
        else '[]'::jsonb end)
      -- where money in went: the invoices it paid and what is still credit
      || public.bank_line_money_in(l)
      -- the money of a supplier: refunds carried, credits to match, bills that wait
      || public.bank_line_supplier_money(l, v_pays_bills, v_reads_bills, v_opens_bills)
      -- the money of the till: deposits carried, deposits to match
      || public.bank_line_till_money(l, v_deposits, public.has_permission(v_ws, 'issueInvoices'))
      || public.bank_line_till_cards(l, coalesce(v_cards, '[]'::jsonb), v_back)
      -- who of the business recorded the payment of the movement; null where nobody did or may be named
      || jsonb_build_object('recorded_by_name', public.bank_line_recorded_by_name(l))
      || public.bank_line_recorded(l, v_recorded, v_fee_bills, v_paid_back, (public.setting_value(v_ws, 'bank.payout_fee_percent') #>> '{}')::int)
      order by l.position)
      from public.bank_statement_lines l
      left join public.bank_statement_candidates(p_statement_id, v_takes_payouts, v_pays_bills) k on k.line_id = l.id
     where l.statement_id = p_statement_id), '[]'::jsonb);
end;
$function$;
revoke execute on function public.bank_statement_lines_v1(uuid) from public, anon;
grant execute on function public.bank_statement_lines_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1693);
