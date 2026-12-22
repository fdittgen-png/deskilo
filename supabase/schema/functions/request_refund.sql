-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_refund(p_invoice_id uuid, p_note text DEFAULT ''::text, p_amount_cents integer DEFAULT NULL::integer, p_day date DEFAULT NULL::date, p_way text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_inv public.invoices; v_actor public.members; v_id uuid; v_payload jsonb; v_amount int; v_due bigint;
begin
  select * into v_inv from public.invoices where id = p_invoice_id;
  -- An unknown document is refused in the words for another business's.
  v_actor := public.my_active_member(v_inv.workspace_id);
  if not public.has_permission(v_inv.workspace_id, 'issueInvoices') then raise exception 'not allowed to refund' using errcode = 'DKN01'; end if;
  -- The payout below pays the amount the rule was asked about: nothing moves the invoice or its credit note in between.
  perform 1 from public.invoices i
   where i.id in (p_invoice_id, v_inv.credit_of_invoice_id) order by i.id for update;
  select * into v_inv from public.invoices where id = p_invoice_id;
  v_amount := abs(v_inv.total_cents);
  -- Whoever approves reads what will be paid out, and is not asked about nothing, nor about a part that would be refused
  -- anyway. A cancelled credit note is refused by the payout itself, in its own words.
  if v_inv.total_cents < 0 and v_inv.voided_at is null then
    v_due := public.credit_note_refund_due_cents(p_invoice_id);
    if exists (select 1 from public.invoice_matches m
                where m.invoice_id = p_invoice_id and (v_due <= 0 or m.status <> 'confirmed' or m.resolution <> 'refunded'))
       or exists (select 1 from public.credit_note_refunds r where r.invoice_id = p_invoice_id and r.status = 'pending')
       or exists (select 1 from public.events e
                   where e.workspace_id = v_inv.workspace_id and e.type = 'refund' and e.status = 'pending'
                     and e.payload ->> 'invoice_id' = p_invoice_id::text) then
      raise exception 'invoice already matched' using errcode = 'DKI06';
    end if;
    if v_due <= 0 then
      raise exception 'nothing is to be paid back on this credit note' using errcode = 'DKI11';
    end if;
    if p_amount_cents <= 0 then
      raise exception 'the amount to pay back is more than zero' using errcode = 'DKB02', detail = 'refund_amount';
    end if;
    if p_amount_cents > v_due then
      raise exception 'more is to be paid back than is still due on this credit note' using errcode = 'DK409';
    end if;
    if p_way is not null and p_way not in ('cash', 'transfer', 'card', 'other', 'credit') then
      raise exception 'unknown way of paying back' using errcode = 'DKB02', detail = 'refund_way';
    end if;
    if p_day is not null then
      perform public.credit_note_refund_day_check(p_invoice_id, p_day);
    end if;
    v_amount := coalesce(p_amount_cents, v_due);
  end if;
  v_payload := jsonb_build_object('invoice_id', p_invoice_id, 'number', v_inv.number, 'amount_cents', v_amount, 'note', left(coalesce(p_note, ''), 300))
    || jsonb_strip_nulls(jsonb_build_object('part_cents', p_amount_cents, 'day', p_day, 'way', p_way));
  if public.validation_requires(v_inv.workspace_id, 'refund', v_amount) then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (v_inv.workspace_id, 'refund', 'submitted', v_actor.id, v_inv.member_id, v_payload, 'pending') returning id into v_id;
    return jsonb_build_object('pending', true, 'event_id', v_id);
  end if;
  perform public.settle_credit_invoice(p_invoice_id, p_note, p_amount_cents, p_day, p_way);
  perform public.record_applied_event(v_inv.workspace_id, 'refund', v_actor.id, v_inv.member_id, v_payload);
  return jsonb_build_object('pending', false);
end $function$
