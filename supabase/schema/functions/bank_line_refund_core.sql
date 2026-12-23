-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_refund_core(p_line_id uuid, p_invoice_id uuid, p_refund_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_links;
  v_invoice public.invoices;
  v_match public.invoice_matches;
  v_part public.credit_note_refunds;
  v_free uuid[];
  v_link uuid;
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  select * into v_done from public.bank_line_links
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    -- a request that named no part is the same request, whichever part it was given
    if v_done.line_id <> p_line_id or v_done.invoice_id is distinct from p_invoice_id
       or (p_refund_id is not null and v_done.refund_id is distinct from p_refund_id) then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'link_id', v_done.id, 'invoice_id', v_done.invoice_id,
      'refund_id', v_done.refund_id, 'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_line.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' then
    raise exception 'a duplicate movement paid nothing back' using errcode = 'DKB02';
  end if;
  if v_line.amount_cents >= 0 then
    raise exception 'money in pays back no refund' using errcode = 'DKB02';
  end if;
  if public.bank_line_status(v_line) <> 'open' or not public.bank_line_is_unmapped(v_line) then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  -- the credit note is locked before its part, in the order in which a part is recorded and approved
  select * into v_invoice from public.invoices
   where id = p_invoice_id and workspace_id = v_ws for update;
  if v_invoice.id is null or v_invoice.total_cents >= 0 or v_invoice.voided_at is not null then
    raise exception 'unknown credit note' using errcode = 'DKB02';
  end if;
  if v_invoice.currency <> v_line.currency then
    raise exception 'the credit note is in another currency than the movement' using errcode = 'DKB02';
  end if;
  select * into v_match from public.invoice_matches where invoice_id = v_invoice.id;
  if v_match.invoice_id is null or v_match.resolution is distinct from 'refunded' then
    raise exception 'this credit note was not refunded' using errcode = 'DKB02';
  end if;
  if v_match.status is distinct from 'confirmed' then
    raise exception 'this refund awaits its validation' using errcode = 'DKB02';
  end if;
  if p_refund_id is not null then
    select * into v_part from public.credit_note_refunds
     where id = p_refund_id and invoice_id = v_invoice.id for update;
    if v_part.id is null then
      raise exception 'unknown part of this credit note' using errcode = 'DKB02';
    end if;
    if v_part.status <> 'confirmed' then
      raise exception 'this refund awaits its validation' using errcode = 'DKB02';
    end if;
    if v_part.way is not distinct from 'credit' then
      raise exception 'this part was kept as credit: no money left' using errcode = 'DKB02';
    end if;
    if v_part.amount_cents <> -v_line.amount_cents then
      raise exception 'the refund and the movement differ in amount' using errcode = 'DKB02';
    end if;
  end if;
  select array_agg(o.refund_id) into v_free
    from public.bank_refund_offers(v_ws, v_line.currency, -v_line.amount_cents::bigint) o
   where o.invoice_id = v_invoice.id and (p_refund_id is null or o.refund_id = p_refund_id);
  if v_free is null then
    -- held already, or of another amount than any part
    if p_refund_id is not null or exists (select 1 from public.bank_statement_lines o
         where o.invoice_id = v_invoice.id and o.amount_cents = v_line.amount_cents) then
      raise exception 'this refund was paid by another movement' using errcode = 'DKB01';
    end if;
    raise exception 'the refund and the movement differ in amount' using errcode = 'DKB02';
  end if;
  if cardinality(v_free) > 1 then
    raise exception 'several parts of this credit note have this amount: name the one' using errcode = 'DKB02';
  end if;
  perform 1 from public.credit_note_refunds where id = v_free[1] for update;
  insert into public.bank_line_links (workspace_id, line_id, kind, invoice_id, refund_id, request_id, actor_member_id)
  values (v_ws, p_line_id, 'refund', v_invoice.id, v_free[1], p_request_id, v_me)
  returning id into v_link;
  update public.bank_statement_lines
     set invoice_id = v_invoice.id, refund_id = v_free[1], matched_by_member_id = v_me, matched_at = now()
   where id = p_line_id
  returning * into v_line;
  return jsonb_build_object('id', p_line_id, 'link_id', v_link, 'invoice_id', v_invoice.id,
    'refund_id', v_line.refund_id, 'replayed', false, 'status', public.bank_line_status(v_line));
end;
$function$
