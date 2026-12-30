-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.credit_note_refund_apply(p_refund_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_r public.credit_note_refunds;
  v_number text;
begin
  select * into strict v_r from public.credit_note_refunds r where r.id = p_refund_id for update;
  if v_r.ledger_id is null then
    select i.number into v_number from public.invoices i where i.id = v_r.invoice_id;
    -- a credit is explicit: it pays the invoice a person chooses, and is never taken off a monthly invoice by itself
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period, allocation_mode)
    values
      (v_r.workspace_id, v_r.member_id,
       case when v_r.way = 'credit' then 'credit' else 'charge' end,
       case when v_r.way = 'credit' then 'adjustment' else 'refund' end, v_r.amount_cents,
       case when v_r.way = 'credit' then 'Credit note ' else 'Refund ' end || v_number
         || case when v_r.note = '' then '' else ' — ' || v_r.note end,
       to_char(public.book_local_day(v_r.workspace_id, v_r.paid_at), 'YYYY-MM'),
       case when v_r.way = 'credit' then 'explicit' else 'legacy' end)
    returning id into v_r.ledger_id;
  end if;
  update public.credit_note_refunds set status = 'confirmed', ledger_id = v_r.ledger_id where id = v_r.id;
  -- the first part's own match, which waited with it
  update public.invoice_matches m set status = 'confirmed', credit_ledger_id = v_r.ledger_id
   where m.invoice_id = v_r.invoice_id and m.event_id = v_r.event_id;
  if found then return; end if;
  -- a further part is dated now, so the aggregate never moves inside a closed period; with several parts no single
  -- ledger entry says what the aggregate says
  update public.invoice_matches m
     set paid_cents = abs(m.paid_cents) + v_r.amount_cents, matched_at = public.business_now(v_r.workspace_id), credit_ledger_id = null,
         note = case when v_r.note = '' then m.note else v_r.note end, by_name = v_r.by_name
   where m.invoice_id = v_r.invoice_id;
  if not found then
    insert into public.invoice_matches
      (workspace_id, invoice_id, paid_cents, resolution, note, status, event_id, credit_ledger_id, by_name)
    values
      (v_r.workspace_id, v_r.invoice_id, v_r.amount_cents, 'refunded', v_r.note, 'confirmed', v_r.event_id,
       v_r.ledger_id, v_r.by_name);
  end if;
end
$function$
