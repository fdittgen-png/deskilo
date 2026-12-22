-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.settle_credit_invoice(p_invoice_id uuid, p_note text DEFAULT ''::text, p_amount_cents integer DEFAULT NULL::integer, p_day date DEFAULT NULL::date, p_way text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid := (select i.workspace_id from public.invoices i where i.id = p_invoice_id);
begin
  perform public.issuing_member(v_ws);
  if public.credit_note_refund_needs_approval(p_invoice_id,
       public.credit_note_refund_check(p_invoice_id, p_amount_cents, p_day, p_way)) then
    raise exception 'this payout waits for a second person' using errcode = 'DKI01', detail = 'approval_required';
  end if;
  perform public.credit_note_refund_pay(p_invoice_id, p_note, p_amount_cents, p_day, p_way);
end;
$function$
