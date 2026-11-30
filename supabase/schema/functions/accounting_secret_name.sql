-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_secret_name(p_connection_id uuid, p_key text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select 'accounting:' || p_connection_id::text || ':' || p_key;
$function$
