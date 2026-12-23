-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_method_ids()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['bank_transfer', 'cash', 'paypal', 'twint', 'card', 'other', 'wero', 'lydia', 'wise', 'cheque'];
$function$
