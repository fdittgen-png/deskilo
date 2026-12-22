-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.credit_note_refund_needs_approval(p_invoice_id uuid, p_amount_cents integer)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid := (select i.workspace_id from public.invoices i where i.id = p_invoice_id);
begin
  if exists (select 1 from public.events e
              where e.workspace_id = v_ws and e.type = 'refund' and e.status = 'pending'
                and e.payload ->> 'invoice_id' = p_invoice_id::text) then
    raise exception 'invoice already matched' using errcode = 'DKI06';
  end if;
  return public.validation_requires(v_ws, 'refund', (p_amount_cents
    + coalesce((select abs(m.paid_cents) from public.invoice_matches m where m.invoice_id = p_invoice_id), 0))::integer);
end
$function$
