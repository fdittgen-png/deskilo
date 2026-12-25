-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_account_form(p_number text, p_bank text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when a.iban ~ '^[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}$' then a.iban
              when a.number <> '' then concat_ws(' ', a.number, nullif(a.bank, '')) end
    from (select upper(regexp_replace(p_number, '[\s-]', '', 'g')) as iban, upper(regexp_replace(p_number, '\s', '', 'g')) as number,
                 upper(regexp_replace(p_bank, '[\s-]', '', 'g')) as bank) a;
$function$
