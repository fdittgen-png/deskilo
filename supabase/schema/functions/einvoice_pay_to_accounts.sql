-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_pay_to_accounts(p_pay_to jsonb)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce(array_agg(distinct a.said collate "C") filter (where a.said is not null), '{}')
    from (select public.einvoice_account_form(p_pay_to ->> k, coalesce(nullif(p_pay_to ->> 'bank_code', ''), p_pay_to ->> 'bic')) as said
            from unnest(array['iban', 'qr_iban', 'account_number']) k) a;
$function$
