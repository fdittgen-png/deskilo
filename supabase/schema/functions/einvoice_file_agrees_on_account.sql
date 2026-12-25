-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_file_agrees_on_account(p_xml text, p_pay_to jsonb)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select coalesce(f.accounts <@ i.accounts and (f.accounts = '{}') = (i.accounts = '{}'), false)
    from (select public.einvoice_file_accounts(p_xml) as accounts) f
   cross join (select public.einvoice_pay_to_accounts(p_pay_to) as accounts) i;
$function$
