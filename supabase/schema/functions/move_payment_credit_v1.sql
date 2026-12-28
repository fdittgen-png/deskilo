-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.move_payment_credit_v1(p_credit_id uuid, p_to_member_id uuid, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_credit public.ledger_entries;
  v_done public.ledger_credit_moves;
  v_reason text := left(btrim(coalesce(p_reason, '')), 300);
  v_to public.members;
  v_to_name text;
  v_reversal uuid;
  v_new uuid;
  v_move uuid;
  v_day date;
begin
  -- Authorised first, locked after: an unknown credit reads as one the
  -- caller may not act on.
  select workspace_id into v_ws from public.ledger_entries where id = p_credit_id;
  if v_ws is null then raise exception 'you may not move this credit' using errcode = '42501'; end if;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = '22023';
  end if;
  perform public.order_payment_hold(p_credit_id);
  select * into v_credit from public.ledger_entries where id = p_credit_id for update;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.ledger_credit_moves
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.from_credit_id <> p_credit_id or v_done.to_member_id <> p_to_member_id then
      raise exception 'this request id was already used for a different request' using errcode = '22023';
    end if;
    return jsonb_build_object('id', v_done.id, 'reversal_id', v_done.reversal_ledger_id,
      'credit_id', v_done.to_credit_id, 'replayed', true);
  end if;
  if v_reason = '' then raise exception 'a reason is required' using errcode = '22023'; end if;
  perform public.refuse_waiting_match_credit(p_credit_id);
  if v_credit.kind <> 'credit' or v_credit.category <> 'payment' then
    raise exception 'only a payment credit is moved' using errcode = '22023';
  end if;
  if exists (select 1 from public.ledger_credit_moves m where m.from_credit_id = p_credit_id
                                                       or m.reversal_ledger_id = p_credit_id) then
    raise exception 'this credit was already moved' using errcode = '22023';
  end if;
  -- the deposit invoice made from this payment goes with it; an invoice somebody assigned it to still refuses
  perform public.order_deposit_payment_back(p_credit_id);
  if exists (select 1 from public.invoice_match_payments p
              where p.payment_ledger_id = p_credit_id or p.credit_ledger_id = p_credit_id)
     or exists (select 1 from public.invoice_matches m
                 where m.payment_ledger_id = p_credit_id or m.credit_ledger_id = p_credit_id) then
    raise exception 'this credit pays an invoice: undo the match first' using errcode = '22023';
  end if;
  if p_to_member_id = v_credit.member_id then
    raise exception 'the credit is already on this member' using errcode = '22023';
  end if;
  select * into v_to from public.members
   where id = p_to_member_id and workspace_id = v_ws;
  if v_to.id is null or (v_to.status = 'exited' and not public.former_member_is_customer(v_to)) then
    raise exception 'unknown or departed member' using errcode = '22023';
  end if;
  -- #3346 — the biller never moves money onto, or off, their own account:
  -- the reason they write is the only trace, and it is theirs to write.
  if p_to_member_id = v_me or v_credit.member_id = v_me then
    raise exception 'you may not move a payment to or from your own account'
      using errcode = '42501';
  end if;
  if exists (select 1 from public.invoices i
              where v_credit.allocation_mode = 'legacy' and i.member_id = v_credit.member_id and i.period = v_credit.period
                and i.voided_at is null) then
    raise exception 'this month is already invoiced to the member: correct that invoice first'
      using errcode = '22023';
  end if;
  -- #3346 — the month must be open on the receiving side too: a credit
  -- landing in an invoiced month reaches the balance but never an invoice.
  if exists (select 1 from public.invoices i
              where v_credit.allocation_mode = 'legacy' and i.member_id = p_to_member_id and i.period = v_credit.period
                and i.voided_at is null) then
    raise exception 'this month is already invoiced to the receiving member: correct that invoice first'
      using errcode = '22023';
  end if;
  v_day := coalesce(v_credit.occurred_on, public.book_local_day(v_ws, v_credit.created_at));
  if public.book_period_closed(v_ws, v_day) then
    raise exception 'this credit is dated inside a closed period of the books' using errcode = '22023';
  end if;

  v_to_name := coalesce(nullif(v_to.managed_name, ''),
                        (select nullif(btrim(concat_ws(' ', p.first_name, p.last_name)), '')
                           from public.profiles p where p.id = v_to.user_id and not public.member_profile_closed(v_to.id)), '');
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode)
  values (v_ws, v_credit.member_id, 'charge', 'adjustment', v_credit.amount_cents,
          left('Payment moved to ' || coalesce(nullif(v_to_name, ''), 'another member') || ': ' || v_reason, 200),
          v_credit.period, v_day, v_credit.allocation_mode)
  returning id into v_reversal;
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode)
  values (v_ws, p_to_member_id, 'credit', 'payment', v_credit.amount_cents,
          v_credit.description, v_credit.period, v_day, v_credit.allocation_mode)
  returning id into v_new;
  insert into public.ledger_credit_moves
    (workspace_id, from_credit_id, reversal_ledger_id, to_credit_id, from_member_id, to_member_id,
     amount_cents, reason, request_id, actor_member_id)
  values (v_ws, p_credit_id, v_reversal, v_new, v_credit.member_id, p_to_member_id,
          v_credit.amount_cents, v_reason, p_request_id, v_me)
  returning id into v_move;
  -- The bank line that brought this money now names the right credit.
  update public.bank_statement_lines set payment_ledger_id = v_new
   where workspace_id = v_ws and payment_ledger_id = p_credit_id;
  return jsonb_build_object('id', v_move, 'reversal_id', v_reversal, 'credit_id', v_new, 'replayed', false);
end;
$function$
