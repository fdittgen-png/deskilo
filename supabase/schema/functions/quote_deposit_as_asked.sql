-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.quote_deposit_as_asked(p_preview jsonb, p_split jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select not exists (
    select 1 from (select (t ->> 'percent')::numeric as percent, t ->> 'category' as category, (t ->> 'gross_cents')::bigint as gross
                     from jsonb_array_elements(case when jsonb_typeof(p_preview -> 'vat_totals') = 'array' then p_preview -> 'vat_totals' else '[]' end) t) a
      full join (select (s ->> 'percent')::numeric as percent, s ->> 'category' as category, sum((s ->> 'gross_minor')::bigint) as gross
                   from jsonb_array_elements(p_split) s group by 1, 2) b
        on a.percent = b.percent and a.category = b.category
     where a.gross is distinct from b.gross)
$function$
