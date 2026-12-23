-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.credit_note_refund_day_check(p_invoice_id uuid, p_day date)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_note public.invoices;
begin
  select * into v_note from public.invoices where id = p_invoice_id;
  if public.book_period_closed(v_note.workspace_id, p_day) then
    raise exception 'this payment is dated inside a closed period of the books: it is booked in the open period'
      using errcode = 'DKB08', detail = jsonb_build_object('day', p_day, 'what', 'payment')::text;
  end if;
  if p_day > public.workspace_today(v_note.workspace_id) then
    raise exception 'the day of a payment is not after today' using errcode = 'DKB02', detail = 'refund_day_future';
  end if;
  if p_day < public.book_local_day(v_note.workspace_id, v_note.issued_at) then
    raise exception 'the day of a payment is not before the credit note' using errcode = 'DKB02', detail = 'refund_day_before';
  end if;
end
$function$
