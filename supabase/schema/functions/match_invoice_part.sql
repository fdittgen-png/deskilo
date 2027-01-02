-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.match_invoice_part(p_actor members, p_invoice_id uuid, p_payment_ledger_id uuid, p_resolution text, p_note text DEFAULT ''::text, p_amount_cents integer DEFAULT NULL::integer, p_claim_source uuid DEFAULT NULL::uuid)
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
$function$
