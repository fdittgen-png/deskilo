-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_late_known(p_sources jsonb, p_invoice_id uuid)
 RETURNS bigint
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(sum((e ->> 'amount_minor')::bigint), 0)::bigint from jsonb_array_elements(coalesce(p_sources, '[]'::jsonb)) e
   where e ->> 'kind' = 'match' and e ->> 'ref' = p_invoice_id::text
$function$
