-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.pair_bank_lines_v1(p_line_id uuid, p_other_line_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_amount bigint;
  v_other_ws uuid;
  v_other_amount bigint;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_other public.bank_statement_lines;
  v_side public.bank_statement_lines;
  v_done public.bank_line_pairs;
  v_window int;
  v_closure uuid;
  v_pair uuid;
begin
  -- Authorised first, locked after. Each side asks the right of its direction: money in is the biller's, money out the
  -- payer's. A line of another business reads as an unknown one.
  select workspace_id, amount_cents into v_ws, v_amount from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, case when v_amount > 0 then 'issueInvoices' else 'recordOutgoingPayments' end);
  select workspace_id, amount_cents into v_other_ws, v_other_amount
    from public.bank_statement_lines where id = p_other_line_id;
  if v_other_ws is distinct from v_ws then
    raise exception 'you may not do this for the bank statements' using errcode = 'DKN01';
  end if;
  perform public.bank_import_actor(v_ws,
    case when v_other_amount > 0 then 'issueInvoices' else 'recordOutgoingPayments' end);
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  -- The two rows are locked in the order of their ids: two pairings of crossed lines wait, they never deadlock.
  perform 1 from public.bank_statement_lines where id in (p_line_id, p_other_line_id) order by id for update;
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  select * into v_other from public.bank_statement_lines where id = p_other_line_id;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_pairs where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if least(v_done.debit_line_id, v_done.credit_line_id) <> least(p_line_id, p_other_line_id)
       or greatest(v_done.debit_line_id, v_done.credit_line_id) <> greatest(p_line_id, p_other_line_id) then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'paired_line_id', p_other_line_id, 'pair_id', v_done.id,
      'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_line.state = 'review' or v_other.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' or v_other.state = 'duplicate' then
    raise exception 'a duplicate movement is already decided' using errcode = 'DKB02';
  end if;
  if v_line.bank_account_id is null or v_other.bank_account_id is null
     or v_line.bank_account_id = v_other.bank_account_id then
    raise exception 'a transfer between own accounts joins two different accounts' using errcode = 'DKB02';
  end if;
  if (v_line.amount_cents > 0) = (v_other.amount_cents > 0) then
    raise exception 'a transfer leaves one account and reaches the other' using errcode = 'DKB02';
  end if;
  if v_line.currency <> v_other.currency or v_line.amount_cents <> -v_other.amount_cents then
    raise exception 'the two movements differ in amount or currency' using errcode = 'DKB02';
  end if;
  v_window := (public.setting_value(v_ws, 'bank.match_window_days') #>> '{}')::int;
  if abs(v_line.value_date - v_other.value_date) > v_window then
    raise exception 'the two movements are further apart than the matching window' using errcode = 'DKB02';
  end if;
  if not public.bank_line_pairable(v_line) or not public.bank_line_pairable(v_other) then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  insert into public.bank_line_pairs (workspace_id, debit_line_id, credit_line_id, request_id, actor_member_id)
  values (v_ws,
          case when v_line.amount_cents < 0 then p_line_id else p_other_line_id end,
          case when v_line.amount_cents < 0 then p_other_line_id else p_line_id end,
          p_request_id, v_me)
  returning id into v_pair;
  -- Each side ends set aside as a transfer between own accounts and names the other. A side that was open gets its
  -- closing record; one already set aside so keeps its own. Nothing is posted: a transfer moves no balance of the
  -- business.
  for v_side in select * from public.bank_statement_lines where id in (p_line_id, p_other_line_id) order by id loop
    v_closure := v_side.closure_id;
    if v_side.state = 'open' then
      insert into public.bank_line_closures (workspace_id, line_id, ending, kind, note, request_id, actor_member_id)
      values (v_ws, v_side.id, 'set_aside', 'own_transfer', '', gen_random_uuid(), v_me)
      returning id into v_closure;
    end if;
    update public.bank_statement_lines
       set state = 'set_aside', closure_id = v_closure,
           paired_line_id = case when v_side.id = p_line_id then p_other_line_id else p_line_id end
     where id = v_side.id;
  end loop;
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  return jsonb_build_object('id', p_line_id, 'paired_line_id', p_other_line_id, 'pair_id', v_pair,
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$function$
