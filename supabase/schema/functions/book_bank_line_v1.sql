-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.book_bank_line_v1(p_line_id uuid, p_category_id uuid, p_vat_rate_id uuid, p_note text, p_request_id uuid, p_fee_cents bigint DEFAULT NULL::bigint, p_own_money boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_in bigint;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.purchase_requests;
  v_digest text;
  v_note text := btrim(coalesce(p_note, ''));
  v_own boolean := coalesce(p_own_money, false);
  v_cost boolean;
  v_amount bigint;
  v_costs bigint;
  -- plain variables, not a record: the insert below names them for an income too, which never reads a category
  v_category_id uuid;
  v_category text := '';
  v_vat jsonb;
  v_net bigint;
  v_deductible bigint := 0;
  v_entry uuid;
begin
  -- Authorised first, locked after. The right follows the line: money in is the biller's, money out the payer's.
  select workspace_id, amount_cents into v_ws, v_in from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, case when v_in < 0 then 'recordOutgoingPayments' else 'issueInvoices' end);
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  v_digest := md5((jsonb_build_object('line_id', p_line_id, 'category_id', p_category_id, 'vat_rate_id', p_vat_rate_id,
                                      'note', v_note, 'fee_cents', p_fee_cents)
                    || case when v_own then '{"own_money": true}'::jsonb else '{}'::jsonb end)::text);
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_done := public.request_stored(v_ws, p_request_id);
  if v_done.id is not null then
    if v_done.operation <> 'book_bank_line_v1' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
  if char_length(v_note) > 300 then
    raise exception 'a note has at most 300 characters' using errcode = 'DKB02';
  end if;
  if v_own and (p_category_id is not null or p_vat_rate_id is not null or p_fee_cents is not null) then
    raise exception 'own money is no cost and no income: it has no category, no VAT and no fee' using errcode = 'DKB02';
  end if;
  -- A movement set aside as "Private" takes this end in one step; the record of the old one stays.
  if v_own and v_line.state = 'set_aside' and v_line.paired_line_id is null and exists (
       select 1 from public.bank_line_closures c where c.id = v_line.closure_id and c.ending = 'set_aside' and c.kind = 'private') then
    insert into public.bank_line_reopenings (workspace_id, line_id, closure_id, reason, request_id, actor_member_id)
    values (v_ws, v_line.id, v_line.closure_id, coalesce(nullif(v_note, ''), 'booked as own money'), p_request_id, v_me);
    update public.bank_statement_lines set state = 'open', closure_id = null where id = v_line.id returning * into v_line;
  end if;
  if v_line.state in ('review', 'duplicate') then
    raise exception 'this movement is to review, or a duplicate: nothing is booked from it' using errcode = 'DKB02';
  end if;
  if v_line.state <> 'open' then
    raise exception 'this movement was decided meanwhile: reopen it first' using errcode = 'DKB01';
  end if;
  if public.bank_line_status(v_line) = 'pending' then
    raise exception 'a match of this movement awaits its validation: decide it there first' using errcode = 'DKB01';
  end if;
  if public.bank_line_refunded_cents(v_line.id) > 0 then
    raise exception 'this movement carries the refund of a supplier: undo that first' using errcode = 'DKB01';
  end if;
  if v_line.currency is distinct from (select upper(w.currency_code) from public.workspaces w where w.id = v_ws) then
    raise exception 'the movement is in another currency than the business' using errcode = 'DKB02';
  end if;

  v_costs := coalesce((select sum(e.amount_cents) from public.bank_line_entries_of(v_line.id) e where e.direction = 'cost'), 0);
  if p_fee_cents is not null then
    if v_line.amount_cents < 0 then
      raise exception 'the bank keeps a fee of money in only' using errcode = 'DKB02';
    end if;
    if p_fee_cents <= 0 or v_costs + p_fee_cents > v_line.amount_cents then
      raise exception 'the fee is more than nothing and at most what the movement brought' using errcode = 'DKB02';
    end if;
    v_cost := true;
    v_amount := p_fee_cents;
  else
    v_cost := v_line.amount_cents < 0 and not v_own;
    v_amount := public.bank_line_left_cents(v_line);
    if v_amount <= 0 or (v_line.amount_cents < 0 and v_line.invoice_id is not null) then
      raise exception 'nothing is left of this movement' using errcode = 'DKB01';
    end if;
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB08', jsonb_build_object('day', v_line.value_date, 'what', 'entry'),
      'this movement is dated inside a closed period of the books');
  end if;

  v_net := v_amount;
  if v_cost then
    select c.category_id, c.snapshot into v_category_id, v_category from public.expense_category_resolve(v_ws, p_category_id, null, null) c;
    if p_vat_rate_id is not null then
      v_vat := public.expense_vat_payload(v_ws, jsonb_build_object('vat_rate_id', p_vat_rate_id));
      select s.net_cents, s.deductible_cents into v_net, v_deductible
        from public.vat_input_split(v_amount, (v_vat ->> 'percent')::numeric, (v_vat ->> 'deductible_pct')::numeric) s;
    end if;
    -- The rule for a bill the person approves alone holds for the costs of the movement together.
    -- Below the limit of the business the right for the movement is enough. The charge of a
    -- bank and the fee it kept are no exception: whoever books chooses the category and the fee.
    if v_costs + v_amount >= public.workspace_limit_minor(v_ws, 'purchase.single_approval_below_units')
       and public.may_decide_own(v_ws, 'approveExpenses', v_me, v_costs + v_amount) is null then
      perform public.refuse_own_decision(v_ws, 'approveExpenses', v_me,
        'another person must approve this cost: the limit in the settings decides from which amount. A bill of the supplier can wait for that approval');
    end if;
  else
    if p_vat_rate_id is not null then
      raise exception 'an income with VAT needs an invoice' using errcode = 'DKB02';
    end if;
    if p_category_id is not null then
      raise exception 'an income names no category of costs' using errcode = 'DKB02';
    end if;
  end if;

  insert into public.bank_line_entries (workspace_id, line_id, direction, amount_cents, category_id, category, vat_rate_id,
    vat_percent, net_cents, tax_cents, deductible_cents, entry_day, note, request_id, actor_member_id)
  values (v_ws, v_line.id, case when v_own then 'own' when v_cost then 'cost' else 'income' end, v_amount, v_category_id, v_category, p_vat_rate_id, (v_vat ->> 'percent')::numeric, v_net, v_amount - v_net,
    v_deductible, v_line.value_date, v_note, p_request_id, v_me)
  returning id into v_entry;
  return public.request_finish(v_ws, p_request_id, 'book_bank_line_v1', v_digest, jsonb_build_object(
    'id', v_line.id, 'entry_id', v_entry, 'entries', public.bank_line_entries_json(v_line.id),
    'left_cents', public.bank_line_left_cents(v_line), 'status', public.bank_line_status(v_line), 'replayed', false));
end;
$function$
