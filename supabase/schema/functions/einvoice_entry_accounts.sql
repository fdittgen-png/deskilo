-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_entry_accounts(p_entry einvoice_inbox)
 RETURNS text[]
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select case when p_entry.source_xml is null then public.einvoice_pay_to_accounts(p_entry.pay_to)
              else public.einvoice_file_accounts(p_entry.source_xml) end;
$function$
