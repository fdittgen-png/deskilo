-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.credit_note_refund_check(p_invoice_id uuid, p_amount_cents integer, p_day date, p_way text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_note public.invoices;
  v_due bigint;
begin
  perform 1 from public.invoices i
   where i.id in (select unnest(array[x.id, x.credit_of_invoice_id]) from public.invoices x where x.id = p_invoice_id)
   order by i.id for update;
  select * into v_note from public.invoices where id = p_invoice_id;
  if v_note.voided_at is not null then
    raise exception 'invoice is voided' using errcode = 'DKI03';
  end if;
  if v_note.total_cents >= 0 then
    raise exception 'not a credit note' using errcode = 'DKB02';
  end if;
  v_due := public.credit_note_refund_due_cents(p_invoice_id);
  if exists (select 1 from public.invoice_matches m
              where m.invoice_id = p_invoice_id and (v_due <= 0 or m.status <> 'confirmed' or m.resolution <> 'refunded'))
     or exists (select 1 from public.credit_note_refunds r where r.invoice_id = p_invoice_id and r.status = 'pending') then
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
  if p_way not in ('cash', 'transfer', 'card', 'other', 'credit') then
    raise exception 'unknown way of paying back' using errcode = 'DKB02', detail = 'refund_way';
  end if;
  if p_day is not null then
    perform public.credit_note_refund_day_check(p_invoice_id, p_day);
  end if;
  return coalesce(p_amount_cents, v_due);
end
$function$
