-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_aside_bank_line_v1(p_line_id uuid, p_kind text, p_note text, p_request_id uuid)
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
  v_done public.bank_line_closures;
  v_note text := btrim(coalesce(p_note, ''));
  v_closure uuid;
begin
  -- Authorised first, locked after. The right follows the line: money in is the biller's, money out the payer's.
  select workspace_id, amount_cents into v_ws, v_amount from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, case when v_amount > 0 then 'issueInvoices' else 'recordOutgoingPayments' end);
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  select * into v_done from public.bank_line_closures
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id or v_done.kind is distinct from p_kind then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'closure_id', v_done.id, 'kind', v_done.kind,
      'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if p_kind is null or p_kind not in ('bank_fee', 'tax', 'own_transfer', 'private', 'other', 'to_clarify') then
    raise exception 'unknown kind of movement set aside' using errcode = 'DKB02';
  end if;
  if char_length(v_note) > 300 then
    raise exception 'the note is longer than 300 characters' using errcode = 'DKB02';
  end if;
  if p_kind = 'other' and v_note = '' then
    raise exception 'say what this movement is' using errcode = 'DKB02';
  end if;
  if v_line.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' then
    raise exception 'a duplicate movement is already decided' using errcode = 'DKB02';
  end if;
  -- #5202: a movement partly paid reads open and is no such end.
  if public.bank_line_status(v_line) <> 'open' or not public.bank_line_is_unmapped(v_line) then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  -- Set aside records that the line needs no match. It records no expense and balances no transfer.
  insert into public.bank_line_closures (workspace_id, line_id, ending, kind, note, request_id, actor_member_id)
  values (v_ws, p_line_id, 'set_aside', p_kind, v_note, p_request_id, v_me)
  returning id into v_closure;
  update public.bank_statement_lines
     set state = case when p_kind = 'to_clarify' then 'open' else 'set_aside' end,
         closure_id = case when p_kind <> 'to_clarify' then v_closure end,
         clarify_id = case when p_kind = 'to_clarify' then v_closure end
   where id = p_line_id
  returning * into v_line;
  return jsonb_build_object('id', p_line_id, 'closure_id', v_closure, 'kind', p_kind,
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$function$
