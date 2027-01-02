-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one more column written by two functions, two more keys in one answer; an app of the last release reads neither)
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
--
-- Nobody can do or read anything more than before, and no stored row changes.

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

select public.set_deskilo_schema_version(1693);
