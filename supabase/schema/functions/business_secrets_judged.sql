-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_secrets_judged()
 RETURNS TABLE(function_name text, goes text, reason text)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  values ('accounting_store_secret', 'by_name', 'named after the connection to an accounting service'),
    ('counter_journal_key_store_v1', 'by_name', 'named after the business'),
    ('counter_tse_connect_v1', 'by_name', 'named after the business'),
    ('einvoice_store_secret', 'by_name', 'named after the business'),
    ('save_business_mail_sender_v1', 'by_name', 'named after the business'),
    ('remote_link_secret_put', 'by_row', 'a row of a link names it in a column that ends with secret_id'),
    ('operator_set_federation_key', 'stays', 'belongs to the server')
$function$
