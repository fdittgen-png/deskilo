-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_transfer_data(p_amounts jsonb, p_currency text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'receipt_type', 'TRANSFER',
    'amounts_per_vat_rate', jsonb_build_array(jsonb_build_object('vat_rate', 'NULL',
      'amount', public.counter_tse_amount((select coalesce(sum(value::bigint), 0)::bigint from jsonb_each_text(p_amounts))))),
    'amounts_per_payment_type', (select coalesce(jsonb_agg(jsonb_build_object('payment_type', key, 'amount', public.counter_tse_amount(value::bigint),
                                                                              'currency_code', p_currency) order by key), '[]'::jsonb)
                                   from jsonb_each_text(p_amounts)))
$function$
