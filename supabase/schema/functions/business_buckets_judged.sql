-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_buckets_judged()
 RETURNS TABLE(bucket text, goes boolean, reason text)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  values ('floor-plans', true, 'plans, pictures and reports, by the business in the path'),
    ('bank-statements', true, 'the files of the bank, by the business in the path'),
    ('invoice-originals', true, 'invoices of suppliers, by the business in the path'),
    ('avatars', false, 'belongs to a person, whose number starts the path')
$function$
