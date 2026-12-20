-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.return_bank_line_out_v1(p_line_id uuid, p_return_line_id uuid, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_back_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_back public.bank_statement_lines;
  v_side public.bank_statement_lines;
  v_done public.bank_line_pairs;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_payments uuid[];
  v_payment uuid;
  v_step uuid;
  v_alloc public.purchase_settlement_allocations;
  v_revision int;
  v_closure uuid;
  v_pair uuid;
begin
  -- Authorised first, locked after: the right of the undo of a payment out, for both lines. A line of another business
  -- reads as an unknown one.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  select workspace_id into v_back_ws from public.bank_statement_lines where id = p_return_line_id;
  if v_back_ws is distinct from v_ws then
    raise exception 'you may not do this for the bank statements' using errcode = 'DKN01';
  end if;
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  -- The two rows are locked in the order of their ids, as a pair of own accounts locks them.
  perform 1 from public.bank_statement_lines where id in (p_line_id, p_return_line_id) order by id for update;
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  select * into v_back from public.bank_statement_lines where id = p_return_line_id;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_pairs where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.kind <> 'returned' or v_done.debit_line_id <> p_line_id or v_done.credit_line_id <> p_return_line_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'paired_line_id', p_return_line_id, 'pair_id', v_done.id,
      'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_reason = '' then
    raise exception 'state why the payment came back' using errcode = 'DKB02';
  end if;
  if char_length(v_reason) > 300 then
    raise exception 'the reason is longer than 300 characters' using errcode = 'DKB02';
  end if;
  if v_line.state = 'review' or v_back.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' or v_back.state = 'duplicate' then
    raise exception 'a duplicate movement is already decided' using errcode = 'DKB02';
  end if;
  if v_line.amount_cents >= 0 or v_back.amount_cents <= 0 then
    raise exception 'a return is money in that brings back money out' using errcode = 'DKB02';
  end if;
  if v_line.bank_account_id is null or v_back.bank_account_id is distinct from v_line.bank_account_id then
    raise exception 'a payment comes back to the account it left' using errcode = 'DKB02';
  end if;
  if v_line.currency <> v_back.currency or v_line.amount_cents <> -v_back.amount_cents then
    raise exception 'the two movements differ in amount or currency' using errcode = 'DKB02';
  end if;
  if v_back.value_date < v_line.value_date then
    raise exception 'the money came back before it left' using errcode = 'DKB02';
  end if;
  if not public.bank_line_returnable(v_line) or v_back.state <> 'open' or not public.bank_line_pairable(v_back) then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  -- Each payment the debit carries, the first one first: unlinked from the line (the payment is reported again), then
  -- each payment of a payable it made reversed (the payable is due again). Both are called as they are, each with a
  -- request id of its own drawn from this one.
  select coalesce(array_agg(x.payment_id order by x.rank, x.at, x.payment_id), '{}') into v_payments
    from (select v_line.outgoing_payment_id as payment_id, 0 as rank, v_line.matched_at as at
          union all
          select b.outgoing_payment_id, 1, b.created_datetime
            from public.bank_line_payments b where b.line_id = p_line_id) x
   where x.payment_id is not null;
  foreach v_payment in array v_payments loop
    v_step := md5(p_request_id::text || v_payment::text)::uuid;
    perform public.unreconcile_bank_line_out_v1(p_line_id, v_reason, v_step, v_payment);
    for v_alloc in
      select a.* from public.purchase_settlement_allocations a
       where a.workspace_id = v_ws and a.payment_id = v_payment and a.kind = 'payment'
         and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id)
       order by a.created_datetime, a.id
    loop
      select o.revision into v_revision from public.purchase_obligations o where o.id = v_alloc.obligation_id;
      perform public.reverse_purchase_allocation_v1(v_ws, v_alloc.id, v_revision, v_reason,
        md5(v_step::text || v_alloc.id::text)::uuid);
    end loop;
  end loop;
  insert into public.bank_line_pairs (workspace_id, debit_line_id, credit_line_id, request_id, actor_member_id, kind)
  values (v_ws, p_line_id, p_return_line_id, p_request_id, v_me, 'returned')
  returning id into v_pair;
  -- Each side ends set aside as a payment that came back, with its closing record, and names the other.
  for v_side in select * from public.bank_statement_lines where id in (p_line_id, p_return_line_id) order by id loop
    insert into public.bank_line_closures (workspace_id, line_id, ending, kind, note, request_id, actor_member_id)
    values (v_ws, v_side.id, 'set_aside', 'returned', v_reason, gen_random_uuid(), v_me)
    returning id into v_closure;
    update public.bank_statement_lines
       set state = 'set_aside', closure_id = v_closure,
           paired_line_id = case when v_side.id = p_line_id then p_return_line_id else p_line_id end
     where id = v_side.id;
  end loop;
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  return jsonb_build_object('id', p_line_id, 'paired_line_id', p_return_line_id, 'pair_id', v_pair,
    'outgoing_payment_ids', to_jsonb(v_payments), 'replayed', false, 'status', public.bank_line_status(v_line));
end;
$function$
