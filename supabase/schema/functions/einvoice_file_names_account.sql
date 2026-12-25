-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_file_names_account(p_xml text, p_pay_to jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce(bool_or(position(a.said in upper(regexp_replace(p_xml, '\s', '', 'g'))) > 0), true)
    from (select upper(regexp_replace(p_pay_to ->> k, '\s', '', 'g')) as said from unnest(array['iban', 'qr_iban', 'account_number']) k) a
   where a.said <> '';
$function$
