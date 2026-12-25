-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_pay_to_accounts(p_pay_to jsonb)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce(array_agg(a.said) filter (where a.said <> ''), '{}')
    from (select upper(regexp_replace(p_pay_to ->> k, '\s', '', 'g')) as said
            from unnest(array['iban', 'qr_iban', 'account_number']) k) a;
$function$
