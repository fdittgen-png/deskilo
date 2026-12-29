-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_lines_differ(p_one jsonb, p_other jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce(jsonb_array_length(p_one) <> jsonb_array_length(p_other) or exists (
    select 1 from jsonb_array_elements(p_one) with ordinality a(l, n) join jsonb_array_elements(p_other) with ordinality b(l, n) using (n)
     where case when a.l ? 'text' and b.l ? 'text' then a.l <> b.l
                else abs((a.l ->> 'net')::bigint - (b.l ->> 'net')::bigint) > 1
                     or (a.l ->> 'quantity')::numeric <> (b.l ->> 'quantity')::numeric
                        and 1 <> case when a.l ? 'text' then (a.l ->> 'quantity')::numeric else (b.l ->> 'quantity')::numeric end end), false);
$function$
