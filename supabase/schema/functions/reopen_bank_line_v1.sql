-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reopen_bank_line_v1(p_line_id uuid, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_amount bigint;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_reopenings;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_closure uuid;
  v_id uuid;
  v_other public.bank_statement_lines;
begin
  -- The right of the line's direction (a payout's arrival is money in: the biller's).
  select workspace_id, amount_cents into v_ws, v_amount from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, case when v_amount > 0 then 'issueInvoices' else 'recordOutgoingPayments' end);
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  -- #5285: a line paired with another is locked with it, in the order of their ids.
  perform 1 from public.bank_statement_lines
   where id in (p_line_id, (select x.paired_line_id from public.bank_statement_lines x where x.id = p_line_id))
   order by id for update;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  select * into v_done from public.bank_line_reopenings
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'reopening_id', v_done.id, 'closure_id', v_done.closure_id,
      'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_reason = '' then
    raise exception 'state why the movement is reopened' using errcode = 'DKB02';
  end if;
  if char_length(v_reason) > 300 then
    raise exception 'the reason is longer than 300 characters' using errcode = 'DKB02';
  end if;
  -- An open movement that is to clarify loses its note.
  v_closure := coalesce(v_line.closure_id, case when public.bank_line_status(v_line) = 'open' then v_line.clarify_id end);
  if v_closure is null then
    raise exception 'this movement is neither set aside nor a payout''s arrival' using errcode = 'DKB01';
  end if;
  insert into public.bank_line_reopenings (workspace_id, line_id, closure_id, reason, request_id, actor_member_id)
  values (v_ws, p_line_id, v_closure, v_reason, p_request_id, v_me)
  returning id into v_id;
  -- Open again: a payout it named may arrive by another line; nothing was posted, so nothing is reversed.
  -- #5285: the other side of a transfer between own accounts is freed too, by the right of its direction.
  if v_line.paired_line_id is not null then
    select * into v_other from public.bank_statement_lines where id = v_line.paired_line_id;
    perform public.bank_import_actor(v_ws,
      case when v_other.amount_cents > 0 then 'issueInvoices' else 'recordOutgoingPayments' end);
  end if;
  update public.bank_statement_lines
     set state = 'open', payout_id = null, closure_id = null, clarify_id = null, paired_line_id = null
   where id = p_line_id
  returning * into v_line;
  if v_other.id is not null then
    insert into public.bank_line_reopenings (workspace_id, line_id, closure_id, reason, request_id, actor_member_id)
    values (v_ws, v_other.id, v_other.closure_id, v_reason, gen_random_uuid(), v_me);
    update public.bank_statement_lines
       set state = 'open', closure_id = null, paired_line_id = null
     where id = v_other.id;
  end if;
  return jsonb_build_object('id', p_line_id, 'reopening_id', v_id, 'closure_id', v_closure,
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$function$
