-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- A payment match that waits for its approval and kept the excess as a credit can be rejected.
--
--   * Rejected or expired, the match takes its credit with it: the invoice is open again and the payment is free again.
--     The credit of an approved match, and any other credit, is still never deleted.
--   * While the match waits its credit is seen on the account but pays nothing: no invoice, no line of a new invoice, and
--     it is not moved (DKI12). It is booked as a credit a person assigns, so no month deducts it by itself.
--   * A credit that was used while it waited, as was possible before, keeps its match from being rejected until that use
--     is undone; the refusal names the invoice (DKI13). The clean-up of old requests leaves such a request waiting.

-- ── what a waiting match kept ─────────────────────────────────────────────
-- Whether a credit is what a match kept of a payment, and that match still waits for its approval.
create or replace function public.match_credit_waits(p_ledger_id uuid)
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select exists (select 1 from public.invoice_match_payments p
                  where p.credit_ledger_id = p_ledger_id
                    and public.invoice_match_event_status_at(p.event_id, 'infinity') = 'pending');
$function$;
revoke execute on function public.match_credit_waits(uuid) from public, anon, authenticated;
comment on function public.match_credit_waits(uuid) is
  'True for a credit kept by an invoice match that still waits for its approval. Whatever takes a credit asks it. Internal: it checks no permission, its callers do.';

-- Refuses the use of a credit whose match waits for its approval; any other credit passes.
create or replace function public.refuse_waiting_match_credit(p_ledger_id uuid)
returns void language plpgsql stable security definer set search_path to 'public' as $function$
begin
  if public.match_credit_waits(p_ledger_id) then
    perform public.refuse('DKI12', p_message => 'this credit waits for the approval of its payment: approve or reject that payment first');
  end if;
end
$function$;
revoke execute on function public.refuse_waiting_match_credit(uuid) from public, anon, authenticated;
comment on function public.refuse_waiting_match_credit(uuid) is
  'Refuses (DKI12) the use of a credit whose match still waits for its approval. Internal: it checks no permission, its callers do.';

-- The number of an invoice that already used the credit kept by the match of a request: as a payment of it, or, for a
-- credit a month deducts by itself, as a line of it. Null when nothing used it.
create or replace function public.match_credit_taken_by(p_event_id uuid)
returns text language sql stable security definer set search_path to 'public' as $function$
  select i.number
    from public.invoice_match_payments p
    join public.ledger_entries le on le.id = p.credit_ledger_id
    join public.invoices i on i.workspace_id = le.workspace_id
   where p.event_id = p_event_id
     and (exists (select 1 from public.invoice_match_payments u where u.payment_ledger_id = le.id and u.invoice_id = i.id)
          or (le.allocation_mode = 'legacy' and i.member_id = le.member_id and i.period = le.period and i.voided_at is null
              and i.issued_at > le.created_at
              and i.lines @> jsonb_build_array(jsonb_build_object('kind', le.category, 'label', le.description))))
   order by i.issued_at, i.id
   limit 1;
$function$;
revoke execute on function public.match_credit_taken_by(uuid) from public, anon, authenticated;
comment on function public.match_credit_taken_by(uuid) is
  'The number of an invoice that already used the credit kept by the match of this request, or null. Internal: it checks no permission, its callers do.';

-- ── the rejection ─────────────────────────────────────────────────────────
-- Keeps the ledger append-only. An entry goes only with a reset, or as the credit of a match that is not approved.
-- restates 0212: 7 of 42 lines change
create or replace function public.ledger_entries_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  o jsonb;
  n jsonb;
begin
  if tg_op = 'UPDATE' then
    -- The six technical columns (#992) are bookkeeping ABOUT the row,
    -- not the money in it, so a touch trigger may move them.
    o := to_jsonb(old) - public.system_column_names();
    n := to_jsonb(new) - public.system_column_names();
    if o = n then return new; end if;
    raise exception 'a ledger entry is never edited: post a new one';
  end if;

  -- DELETE.
  if coalesce(current_setting('deskilo.ledger_reset', true), '') = tg_relid::text then
    return old;
  end if;
  if old.kind = 'credit' and old.category = 'payment' and (
       exists (select 1 from public.invoice_matches m
                where m.credit_ledger_id = old.id)
    or exists (select 1 from public.invoice_match_payments p
                where p.credit_ledger_id = old.id)) then
    return old;
  end if;
  -- What a match kept as a credit goes when that match is rejected. The request is then waiting (it expires) or just
  -- rejected; that of an approved match is confirmed for good, so its credit is never deleted.
  if old.kind = 'credit' and old.category = 'adjustment' and exists (
       select 1 from public.invoice_match_payments p join public.events e on e.id = p.event_id
        where p.credit_ledger_id = old.id and e.type = 'invoice_payment' and e.status in ('pending', 'rejected')) then
    return old;
  end if;
  raise exception
    'a ledger entry is never deleted: only a payment credit still awaiting '
    'validation may be released';
end;
$function$;
revoke execute on function public.ledger_entries_append_only() from public, anon, authenticated;
comment on function public.ledger_entries_append_only() is
  'Keeps the ledger append-only: an entry is never edited, and deleted only by a reset or as the credit of a match that is rejected or expires.';

-- Undoes what the match of a rejected or expired request held: its credit, its part, and the grouping it was made for.
-- restates 0144: 6 of 38 lines change
create or replace function public.release_invoice_payment(p_event_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_event public.events;
  v_settlement uuid;
  v_taken_by text;
begin
  select * into v_event from public.events where id = p_event_id;
  if v_event.id is null then return; end if;
  -- Deleting a credit deletes the parts it pays: an invoice that has one would lose its money without a word.
  v_taken_by := public.match_credit_taken_by(p_event_id);
  if v_taken_by is not null then
    perform public.refuse('DKI13', jsonb_build_object('number', v_taken_by),
      'the credit of this payment already pays an invoice: undo that first');
  end if;
  delete from public.ledger_entries
    where id = (select credit_ledger_id from public.invoice_matches
                 where event_id = p_event_id);
  delete from public.invoice_matches where event_id = p_event_id;
  delete from public.ledger_entries
    where id in (select credit_ledger_id
                   from public.invoice_match_payments
                  where event_id = p_event_id
                    and credit_ledger_id is not null);
  delete from public.invoice_match_payments where event_id = p_event_id;
  if coalesce(v_event.payload->>'kind', '') = 'settlement' then
    v_settlement := (v_event.payload->>'invoice_id')::uuid;
    update public.invoices set settled_by_invoice_id = null
      where settled_by_invoice_id = v_settlement;
    update public.invoices
       set voided_at = now(), voided_by_name = 'validation'
     where id = v_settlement and voided_at is null;
  end if;
end;
$function$;
revoke execute on function public.release_invoice_payment(uuid) from public, anon, authenticated;
comment on function public.release_invoice_payment(uuid) is
  'Releases what the match of a rejected or expired request held. Refuses (DKI13) while an invoice uses the credit it kept. Internal: it checks no permission, its callers do.';

-- ── the lines of a new invoice ─────────────────────────────────────────────
-- What a month of a member puts on an invoice, less the credits the month deducts.
-- restates 1235: 2 of 128 lines change
create or replace function public.invoice_lines_for(p_member_id uuid, p_period text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_stmt jsonb;
  v_lines jsonb := '[]'::jsonb;
  v_row record;
  v_workspace uuid;
  v_default numeric;
  v_tariff numeric;
  v_acc record;
  -- #985 — the date whose rate this month's supplies carry.
  v_tax_point date;
begin
  v_stmt := public.member_statement(p_member_id, p_period);
  select workspace_id into v_workspace from public.members where id = p_member_id;
  -- The workspace's day, the tax point create_invoice takes for the same period: on the database's day (UTC) a
  -- workspace far from UTC showed, near midnight, the rate of another day than the one its invoice is taxed on.
  v_tax_point := public.workspace_vat_tax_point(v_workspace, p_period);
  v_default := public.workspace_default_vat_percent(v_workspace, v_tax_point);
  v_tariff := public.workspace_tariff_vat_percent(v_workspace, v_tax_point);

  if (v_stmt->>'fee_cents')::int > 0 then
    v_lines := v_lines || jsonb_build_object(
      'kind', 'subscription',
      'label', v_stmt->>'subscription_pct',
      'quantity', 1,
      'vat_percent', v_tariff,
      'amount_cents', (v_stmt->>'fee_cents')::int);
  end if;
  if (v_stmt->>'overage_cents')::int > 0 then
    v_lines := v_lines || jsonb_build_object(
      'kind', 'overage',
      'label', '',
      'quantity', (v_stmt->>'extra_half_days')::int,
      'vat_percent', v_tariff,
      'amount_cents', (v_stmt->>'overage_cents')::int);
  end if;
  if jsonb_typeof(v_stmt->'accessory_supplement_by_rate') = 'array' then
    for v_acc in
      select (e.value->>'percent')::numeric as percent,
             (e.value->>'cents')::int as cents
        from jsonb_array_elements(v_stmt->'accessory_supplement_by_rate') e
    loop
      if v_acc.cents > 0 then
        v_lines := v_lines || jsonb_build_object(
          'kind', 'accessories', 'label', '', 'quantity', 1,
          'vat_percent', v_acc.percent,
          'amount_cents', v_acc.cents);
      end if;
    end loop;
  elsif coalesce((v_stmt->>'accessory_supplement_cents')::int, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'kind', 'accessories', 'label', '', 'quantity', 1,
      'vat_percent', v_default,
      'amount_cents', (v_stmt->>'accessory_supplement_cents')::int);
  end if;
  if coalesce((v_stmt->>'level_supplement_cents')::int, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'kind', 'level', 'label', '', 'quantity', 1,
      'vat_percent', v_default,
      'amount_cents', (v_stmt->>'level_supplement_cents')::int);
  end if;
  if coalesce((v_stmt->>'office_supplement_cents')::int, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'kind', 'office', 'label', '', 'quantity', 1,
      'vat_percent', v_default,
      'amount_cents', (v_stmt->>'office_supplement_cents')::int);
  end if;
  if coalesce((v_stmt->>'desk_supplement_cents')::int, 0) > 0 then
    v_lines := v_lines || jsonb_build_object(
      'kind', 'desk', 'label', '', 'quantity', 1,
      'vat_percent', v_default,
      'amount_cents', (v_stmt->>'desk_supplement_cents')::int);
  end if;

  for v_row in
    select kind, category, description, text_facts,
           (select rc.id from public.reservation_charges rc where rc.ledger_charge_id = le.id limit 1) as rental_charge,
           (amount_cents - case when le.kind = 'credit' and le.category = 'expense'
                                then public.purchase_credit_paid(le.id) else 0 end
                     - case when le.kind = 'credit'
                            then public.payment_used_cents(le.id) else 0 end)::int
             as amount_cents,
           vat_percent, supply_class
      from public.ledger_entries le
     where le.member_id = p_member_id
       and le.period = p_period
       and (le.kind <> 'credit' or le.allocation_mode = 'legacy')
       -- the credit of a match that waits for its approval pays nothing yet
       and (le.kind <> 'credit' or not public.match_credit_waits(le.id))
       and (le.kind <> 'charge' or public.ledger_charge_own_invoice(le.id) is null)
       and not exists (select 1 from public.ledger_credit_moves mv
                        where le.id in (mv.from_credit_id, mv.reversal_ledger_id))
       and ((le.kind = 'charge'
             and le.category in ('service', 'package', 'adjustment'))
         or (le.kind = 'credit'
             and le.category in ('payment', 'expense', 'adjustment')))
     order by le.created_at
  loop
    -- #2574: a claim paid in cash states only what is left of its credit.
    if v_row.amount_cents <= 0 then continue; end if;
    v_lines := v_lines || (jsonb_build_object(
      'kind', v_row.category,
      'supply', v_row.supply_class,
      'label', v_row.description,
      'quantity', 1,
      -- The rate stamped when the charge was booked; else the default
      -- at the period's tax point. A credit is money moving: no VAT.
      'vat_percent', case when v_row.kind = 'credit'
                          then coalesce(v_row.vat_percent, 0)
                          else coalesce(v_row.vat_percent, v_default) end,
      'amount_cents', case when v_row.kind = 'credit'
                           then -v_row.amount_cents
                           else v_row.amount_cents end)
      -- #3809: the description as facts, frozen into the signed line.
      || case when v_row.text_facts is null then '{}'::jsonb
              else jsonb_build_object('text', v_row.text_facts) end
      || case when v_row.rental_charge is null then '{}'::jsonb
              else jsonb_build_object('reservation_charge_id', v_row.rental_charge) end);
  end loop;

  return v_lines;
end;
$function$;
comment on function public.invoice_lines_for(uuid, text) is
  'The lines of a member''s month: fees, charges, and the credits the month deducts by itself. A credit whose match waits for its approval is left out.';

-- ── the other users of a credit ────────────────────────────────────────────
-- Puts p_new where p_old stands exactly once; null otherwise.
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
  -- a match: a waiting credit pays nothing, and what a waiting match keeps is a credit a person assigns. A month that
  -- deducted it by itself would have to leave it out while it waits, and would then never deduct it.
  v_def := pg_get_functiondef('public.match_invoice_part(public.members, uuid, uuid, text, text, integer, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_payment.id is null then raise exception 'unknown payment' using errcode = 'DKB02'; end if;$o$,
    $n$  if v_payment.id is null then raise exception 'unknown payment' using errcode = 'DKB02'; end if;
  perform public.refuse_waiting_match_credit(p_payment_ledger_id);$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if p_resolution = 'over_credit_note' then$o$,
    $n$  v_has_policy := exists (
    select 1 from public.validation_policies vp
    where vp.workspace_id = v_invoice.workspace_id
      and (vp.event_type = 'invoice_payment' or vp.event_type is null));

  if p_resolution = 'over_credit_note' then$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$       to_char(public.workspace_today(v_invoice.workspace_id), 'YYYY-MM'), v_payment.allocation_mode)$o$,
    $n$       to_char(public.workspace_today(v_invoice.workspace_id), 'YYYY-MM'),
       -- a credit that waits is assigned by a person: no month deducts it by itself
       case when v_has_policy then 'explicit' else v_payment.allocation_mode end)$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$    returning id into v_credit_id;
  end if;

  v_has_policy := exists (
    select 1 from public.validation_policies vp
    where vp.workspace_id = v_invoice.workspace_id
      and (vp.event_type = 'invoice_payment' or vp.event_type is null));$o$,
    $n$    returning id into v_credit_id;
  end if;$n$);
  if v_def is null then
    raise exception 'an anchor of match_invoice_part is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- one payment over several invoices
  v_def := pg_get_functiondef('public.apply_payment_to_invoices(uuid, uuid, jsonb, text)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_payment.id is null then raise exception 'unknown payment'; end if;$o$,
    $n$  if v_payment.id is null then raise exception 'unknown payment'; end if;
  perform public.refuse_waiting_match_credit(p_payment_ledger_id);$n$);
  if v_def is null then
    raise exception 'an anchor of apply_payment_to_invoices is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- a credit moved to another member
  v_def := pg_get_functiondef('public.move_payment_credit_v1(uuid, uuid, text, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_credit.kind <> 'credit' or v_credit.category <> 'payment' then$o$,
    $n$  perform public.refuse_waiting_match_credit(p_credit_id);
  if v_credit.kind <> 'credit' or v_credit.category <> 'payment' then$n$);
  if v_def is null then
    raise exception 'an anchor of move_payment_credit_v1 is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;

  -- the clean-up of old requests: one that cannot be released is left waiting, or none would ever expire
  v_def := pg_get_functiondef('public.sweep_pending_events(uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$       and e.type = 'invoice_payment'$o$,
    $n$       and e.type = 'invoice_payment' and public.match_credit_taken_by(e.id) is null$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$  select e.id, null, 'reject', true from public.events e$o$,
    $n$  select e.id, null, 'reject', true from public.events e
    join lateral (select public.match_credit_taken_by(e.id) as number) taken on taken.number is null$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$      and action not in ('created','modified')$o$,
    $n$      and action not in ('created','modified') and public.match_credit_taken_by(id) is null$n$);
  if v_def is null then
    raise exception 'an anchor of sweep_pending_events is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1318);
