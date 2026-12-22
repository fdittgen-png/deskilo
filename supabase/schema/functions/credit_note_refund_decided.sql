-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.credit_note_refund_decided()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_r public.credit_note_refunds;
  v_note public.invoices;
begin
  select * into v_r from public.credit_note_refunds r where r.event_id = new.id and r.status = 'pending';
  if v_r.id is null then return new; end if;
  if new.status <> 'confirmed' then
    delete from public.ledger_entries where id = v_r.ledger_id;
    delete from public.invoice_matches m where m.event_id = new.id and m.status = 'pending';
    delete from public.credit_note_refunds where id = v_r.id;
    return new;
  end if;
  select * into v_note from public.invoices where id = v_r.invoice_id;
  perform 1 from public.invoices i
   where i.id in (v_note.id, v_note.credit_of_invoice_id) order by i.id for update;
  select * into v_note from public.invoices where id = v_r.invoice_id;
  if v_note.voided_at is not null then
    raise exception 'invoice is voided' using errcode = 'DKI03';
  end if;
  if not exists (select 1 from public.invoice_matches m where m.event_id = new.id)
     and v_r.amount_cents > public.credit_note_refund_due_cents(v_r.invoice_id) then
    raise exception 'more is to be paid back than is still due on this credit note' using errcode = 'DK409';
  end if;
  perform public.credit_note_refund_apply(v_r.id);
  return new;
end
$function$
