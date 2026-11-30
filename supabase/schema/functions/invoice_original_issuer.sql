-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_original_issuer(p_name text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when public.invoice_original_invoice(p_name) is not null
              then coalesce(public.has_permission(((storage.foldername(p_name))[1])::uuid, 'issueInvoices'), false)
              else false end;
$function$
