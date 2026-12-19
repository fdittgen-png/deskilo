-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_payment_reference(p_legal_snapshot jsonb, p_qr_iban text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select nullif(case when btrim(coalesce(p_qr_iban, '')) <> '' then p_legal_snapshot ->> 'qrr'
                     else p_legal_snapshot ->> 'rf' end, '');
$function$
