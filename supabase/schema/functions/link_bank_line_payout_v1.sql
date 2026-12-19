-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.link_bank_line_payout_v1(p_line_id uuid, p_payout_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_closures;
  v_payout public.provider_payouts;
  v_closure uuid;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_closures
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id or v_done.payout_id is distinct from p_payout_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'closure_id', v_done.id, 'payout_id', v_done.payout_id,
      'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_line.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' then
    raise exception 'a duplicate movement is no payout''s arrival' using errcode = 'DKB02';
  end if;
  if v_line.amount_cents <= 0 then
    raise exception 'money out is no payout''s arrival' using errcode = 'DKB02';
  end if;
  -- #5202: a movement partly paid reads open and is no such end.
  if public.bank_line_status(v_line) <> 'open' or not public.bank_line_is_unmapped(v_line) then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  select * into v_payout from public.provider_payouts
   where id = p_payout_id and workspace_id = v_ws for update;
  if v_payout.id is null then
    raise exception 'unknown payout' using errcode = 'DKB02';
  end if;
  if v_payout.status in ('failed', 'canceled') then
    raise exception 'this payout did not reach the bank' using errcode = 'DKB02';
  end if;
  if v_payout.currency <> v_line.currency then
    raise exception 'the payout is in another currency than the movement' using errcode = 'DKB02';
  end if;
  if v_payout.amount_cents <> v_line.amount_cents then
    raise exception 'the payout and the movement differ in amount' using errcode = 'DKB02';
  end if;
  if exists (select 1 from public.bank_statement_lines o where o.payout_id = p_payout_id) then
    raise exception 'this payout already arrived by another movement' using errcode = 'DKB01';
  end if;
  -- The line is evidence of the arrival: the payout's receipt is the provider's report's posting, never this.
  insert into public.bank_line_closures (workspace_id, line_id, ending, payout_id, request_id, actor_member_id)
  values (v_ws, p_line_id, 'payout', p_payout_id, p_request_id, v_me)
  returning id into v_closure;
  update public.bank_statement_lines
     set state = 'payout', payout_id = p_payout_id, closure_id = v_closure
   where id = p_line_id
  returning * into v_line;
  return jsonb_build_object('id', p_line_id, 'closure_id', v_closure, 'payout_id', p_payout_id,
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$function$
