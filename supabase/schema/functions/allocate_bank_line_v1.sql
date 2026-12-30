-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.allocate_bank_line_v1(p_line_id uuid, p_allocations jsonb, p_note text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.purchase_requests;
  v_parts jsonb;
  v_digest text;
  v_part record;
  v_invoice public.invoices;
  v_member uuid;
  v_whole boolean;
  v_who record;
  v_need bigint;
  v_left bigint;
  v_ledger uuid;
  v_due bigint;
  v_note text := btrim(coalesce(p_note, ''));
  v_from uuid[];
  v_free bigint[];
  v_usable bigint;
  v_waiting bigint;
  v_i int := 1;
  v_rest bigint;
  v_take bigint;
  v_last uuid;
  v_answer jsonb;
begin
  -- Authorised first, locked after: an unknown line has no business, and the guard turns that away as it turns away
  -- a caller without the right.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  if jsonb_typeof(p_allocations) is distinct from 'array' then
    raise exception 'the parts are a list' using errcode = 'DKB02';
  end if;
  if jsonb_array_length(p_allocations) = 0 then
    raise exception 'no invoice to pay' using errcode = 'DKB02';
  end if;
  if exists (select 1 from jsonb_array_elements(p_allocations) x
              where coalesce(x ->> 'invoice_id', '') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$'
                 or coalesce(x ->> 'amount_cents', '') !~ '^[1-9][0-9]{0,9}$'
                 or coalesce(x ->> 'due_cents', '') !~ '^-?[0-9]{1,10}$') then
    raise exception 'each part names an invoice, a positive amount and the amount due that was seen' using errcode = 'DKB02';
  end if;
  if (select count(distinct lower(x ->> 'invoice_id')) from jsonb_array_elements(p_allocations) x)
     <> jsonb_array_length(p_allocations) then
    raise exception 'an invoice appears twice' using errcode = 'DKB02';
  end if;
  select jsonb_agg(jsonb_build_object('invoice_id', (x ->> 'invoice_id')::uuid, 'amount_cents', (x ->> 'amount_cents')::bigint,
                                      'due_cents', (x ->> 'due_cents')::bigint) order by n)
    into v_parts from jsonb_array_elements(p_allocations) with ordinality as a(x, n);
  v_digest := md5(jsonb_build_object('line_id', p_line_id, 'parts', v_parts, 'note', v_note)::text);

  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  -- The same request again answers what it answered first and changes nothing.
  v_done := public.request_stored(v_ws, p_request_id);
  if v_done.id is not null then
    if v_done.operation <> 'allocate_bank_line_v1' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
  if public.bank_line_deposited_cents(v_line.id) > 0 then
    raise exception 'this movement carries money brought to the bank from the till: undo that first' using errcode = 'DKB01';
  end if;
  if public.bank_line_refunded_cents(v_line.id) > 0 then
    raise exception 'this movement carries the refund of a supplier: undo that first' using errcode = 'DKB01';
  end if;
  if v_line.amount_cents <= 0 then
    raise exception 'money out settles no invoice' using errcode = 'DKB02';
  end if;
  if v_line.payment_ledger_id is null and v_line.amount_cents > 0 and v_line.state = 'open'
     and public.bank_line_left_cents(v_line) <= 0 then
    raise exception 'this movement is booked as an income: undo that first' using errcode = 'DKB01';
  end if;
  if v_line.state in ('review', 'duplicate') then
    raise exception 'this movement is to review, or a duplicate: it settles nothing' using errcode = 'DKB02';
  end if;
  if v_line.state <> 'open' then
    raise exception 'this movement was decided meanwhile: reopen it first' using errcode = 'DKB01';
  end if;
  if public.bank_line_status(v_line) = 'pending' then
    raise exception 'a match of this movement awaits its validation: decide it there first' using errcode = 'DKB01';
  end if;

  -- The lock order of the matching: the invoices by id, then the payment, then the credits made from it.
  perform 1 from public.invoices
   where workspace_id = v_ws and id in (select (x ->> 'invoice_id')::uuid from jsonb_array_elements(v_parts) x)
   order by id for update;
  v_ledger := v_line.payment_ledger_id;
  if v_ledger is not null then
    select member_id into v_member from public.ledger_entries where id = v_ledger for update;
    perform 1 from public.ledger_entries
     where id in (select c.ledger_id from public.bank_line_receipts_of(v_line) r
                   cross join lateral public.bank_receipt_credits(r.ledger_id) c) order by id for update;
  end if;
  -- Recorded whole for one customer, the movement has nothing left for another.
  v_whole := v_ledger is not null and not public.bank_line_is_spread(v_line);

  -- Every part is judged before anything is written.
  for v_part in
    select (x ->> 'invoice_id')::uuid as invoice_id, (x ->> 'amount_cents')::bigint as amount,
           (x ->> 'due_cents')::bigint as seen
      from jsonb_array_elements(v_parts) with ordinality as a(x, n) order by n
  loop
    select * into v_invoice from public.invoices where id = v_part.invoice_id and workspace_id = v_ws;
    if v_invoice.id is null then
      raise exception 'unknown invoice' using errcode = 'DKB02';
    end if;
    if v_invoice.currency <> v_line.currency then
      raise exception 'the invoice is in another currency than the movement' using errcode = 'DKB02';
    end if;
    if v_invoice.member_id is null then
      raise exception 'an invoice names no customer' using errcode = 'DKB02';
    end if;
    if v_whole and not public.member_same_person(v_invoice.member_id, v_member) then
      raise exception 'this payment is recorded for another customer: take it back first' using errcode = 'DKB04',
        detail = jsonb_build_object('reason', 'recorded_for', 'member_id', v_member, 'customer',
          (select coalesce(nullif(m.managed_name, ''),
                           (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id and not public.member_profile_closed(m.id)), '')
             from public.members m where m.id = v_member))::text;
    end if;
    -- The amount due has one rule, the one the screen read: a figure that moved meanwhile asks for a new review.
    v_due := public.invoice_still_due_cents(v_invoice.id);
    if v_due <> v_part.seen then
      raise exception 'the amount due changed meanwhile' using errcode = 'DK409',
        detail = jsonb_build_object('invoice_id', v_invoice.id, 'seen_cents', v_part.seen, 'due_cents', v_due)::text;
    end if;
    if v_part.amount > v_due then
      raise exception 'a part is more than what is due on its invoice' using errcode = 'DKB02';
    end if;
    if v_invoice.settled_by_invoice_id is not null then
      raise exception 'the invoice is settled by another document' using errcode = 'DKB02';
    end if;
    -- One payment pays an invoice once: the matching would refuse a second part without a code the app can map.
    if exists (select 1 from public.bank_line_receipts_of(v_line) r
                cross join lateral public.bank_receipt_credits(r.ledger_id) c
                join public.invoice_match_payments p on p.payment_ledger_id = c.ledger_id
               where p.invoice_id = v_invoice.id) then
      raise exception 'this receipt already pays this invoice: undo that part first' using errcode = 'DKB02';
    end if;
  end loop;

  -- One customer on a movement without a payment: the whole movement is that customer's, as an app in use knows it.
  if v_ledger is null and not public.bank_line_is_spread(v_line) and (select count(distinct public.member_record_kept(i.member_id)) from public.invoices i
                            where i.id in (select (x ->> 'invoice_id')::uuid from jsonb_array_elements(v_parts) x)) = 1 then
    select public.member_record_kept(member_id) into v_member from public.invoices where id = (v_parts -> 0 ->> 'invoice_id')::uuid;
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
    values
      (v_ws, v_member, 'credit', 'payment', v_line.amount_cents::int,
       left(coalesce(nullif(v_line.reference, ''), nullif(v_line.end_to_end_id, ''),
                     nullif(v_line.remittance, ''), v_line.transaction_id), 200),
       to_char(v_line.value_date, 'YYYY-MM'), v_line.value_date)
    returning id into v_ledger;
    update public.bank_statement_lines
       set payment_ledger_id = v_ledger, matched_by_member_id = v_me, matched_at = public.business_now(v_ws)
     where id = p_line_id
    returning * into v_line;
    v_whole := true;
  end if;

  -- The customers, in the order of their first part: each pays from what their own payments of this movement still hold,
  -- and the rest from a further payment made of what the movement has left.
  for v_who in
    select public.member_record_kept(i.member_id) as member_id, sum((x ->> 'amount_cents')::bigint)::bigint as cents, min(n) as pos
      from jsonb_array_elements(v_parts) with ordinality as a(x, n)
      join public.invoices i on i.id = (x ->> 'invoice_id')::uuid
     group by 1 order by min(n)
  loop
    -- What the parts are paid from: the receipt first, then the credits made from it, oldest first.
    select array_agg(s.ledger_id order by s.is_receipt desc, s.created_at, s.ledger_id),
           array_agg(case when s.waiting then 0 else s.free end order by s.is_receipt desc, s.created_at, s.ledger_id),
           coalesce(sum(s.free) filter (where not s.waiting), 0), coalesce(sum(s.free) filter (where s.waiting), 0)
      into v_from, v_free, v_usable, v_waiting
      from (select c.ledger_id, c.waiting, c.ledger_id = r.ledger_id as is_receipt, le.created_at,
                   greatest(coalesce(public.payment_left_cents(c.ledger_id), 0), 0) as free
              from public.bank_line_receipts_of(v_line) r
              cross join lateral public.bank_receipt_credits(r.ledger_id) c
              join public.ledger_entries le on le.id = c.ledger_id
             where le.member_id = any (public.member_records(v_who.member_id))) s;
    v_need := v_who.cents - v_usable;
    if v_need > 0 and v_need <= v_waiting then
      raise exception 'the credit of this movement awaits the validation of its match' using errcode = 'DKB01';
    end if;
    if v_need > 0 then
      v_left := case when v_whole then 0 else public.bank_line_left_cents(v_line) end;
      if v_need > v_left then
        raise exception 'the parts are more than what is left of the receipt' using errcode = 'DKB02';
      end if;
      -- Exactly this customer's parts; only an assignment spends it, never the invoice of a month.
      insert into public.ledger_entries
        (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode)
      values
        (v_ws, v_who.member_id, 'credit', 'payment', v_need::int,
         left(coalesce(nullif(v_line.reference, ''), nullif(v_line.end_to_end_id, ''),
                       nullif(v_line.remittance, ''), v_line.transaction_id), 200),
         to_char(v_line.value_date, 'YYYY-MM'), v_line.value_date, 'explicit')
      returning id into v_ledger;
      if v_line.payment_ledger_id is null then
        update public.bank_statement_lines
           set payment_ledger_id = v_ledger, matched_by_member_id = v_me, matched_at = public.business_now(v_ws)
         where id = p_line_id
        returning * into v_line;
      else
        insert into public.bank_line_receipts (workspace_id, line_id, payment_ledger_id, member_id, amount_cents, actor_member_id)
        values (v_ws, p_line_id, v_ledger, v_who.member_id, v_need::int, v_me);
      end if;
      v_from := v_from || v_ledger;
      v_free := v_free || v_need;
    end if;

    -- A part below the amount due needs a note: without one the bank's own text says where the money came from.
    v_i := 1;
    for v_part in
      select (x ->> 'invoice_id')::uuid as invoice_id, (x ->> 'amount_cents')::bigint as amount
        from jsonb_array_elements(v_parts) with ordinality as a(x, n)
        join public.invoices i on i.id = (x ->> 'invoice_id')::uuid
       where i.member_id = any (public.member_records(v_who.member_id)) order by n
    loop
      v_rest := v_part.amount;
      while v_rest > 0 loop
        while v_free[v_i] = 0 loop v_i := v_i + 1; end loop;
        v_take := least(v_rest, v_free[v_i]);
        perform public.match_invoice(v_part.invoice_id, v_from[v_i],
          case when v_take = public.invoice_still_due_cents(v_part.invoice_id) then 'exact' else 'under_accepted' end,
          coalesce(nullif(v_note, ''), nullif((select description from public.ledger_entries where id = v_line.payment_ledger_id), ''),
                   v_line.value_date::text), v_take::int);
        v_free[v_i] := v_free[v_i] - v_take;
        v_rest := v_rest - v_take;
        if v_from[v_i] = v_line.payment_ledger_id then v_last := v_part.invoice_id; end if;
      end loop;
    end loop;
  end loop;
  v_ledger := v_line.payment_ledger_id;

  -- An app of the last release reads one invoice, the last one the receipt itself pays, and undoes that one. A part paid
  -- from a credit is not that, and a line attached to a declared payment is detached instead: both leave it as it is.
  if v_last is not null
     and not exists (select 1 from public.bank_line_links k
                      where k.line_id = p_line_id and k.kind = 'declared' and k.payment_ledger_id = v_ledger
                        and not exists (select 1 from public.bank_line_unlinks u where u.link_id = k.id)) then
    update public.bank_statement_lines
       set invoice_id = v_last, matched_by_member_id = v_me, matched_at = public.business_now(v_ws)
     where id = p_line_id;
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  v_answer := jsonb_build_object('id', p_line_id, 'payment_ledger_id', v_ledger, 'replayed', false,
                                 'status', public.bank_line_status(v_line)) || public.bank_line_money_in(v_line);
  return public.request_finish(v_ws, p_request_id, 'allocate_bank_line_v1', v_digest, v_answer);
end;
$function$
