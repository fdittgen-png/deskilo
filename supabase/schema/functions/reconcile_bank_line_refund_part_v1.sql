-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reconcile_bank_line_refund_part_v1(p_line_id uuid, p_invoice_id uuid, p_refund_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_refund_id is null then
    raise exception 'name the part of the refund' using errcode = 'DKB02';
  end if;
  return public.bank_line_refund_core(p_line_id, p_invoice_id, p_refund_id, p_request_id);
end;
$function$
