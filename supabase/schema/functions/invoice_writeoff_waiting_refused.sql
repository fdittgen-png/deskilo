-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_writeoff_waiting_refused(p_invoice_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_waiting bigint := (select b.waiting from public.invoice_balance(p_invoice_id) b);
begin
  if v_waiting > 0 then
    perform public.refuse('DKI17', jsonb_build_object('waiting_cents', v_waiting), 'a payment of this invoice waits for its approval');
  end if;
end
$function$
