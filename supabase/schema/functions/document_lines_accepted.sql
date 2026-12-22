-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_lines_accepted(p_workspace_id uuid, p_lines jsonb, p_returns text, p_order uuid, p_currency text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(e -> 'line_id' order by i), '[]'::jsonb)
    from jsonb_array_elements(case when jsonb_typeof(p_lines) = 'array' then p_lines else '[]'::jsonb end)
         with ordinality t(e, i)
   where e ->> 'price_source' <> 'manual'
     and coalesce(e ->> 'item_id', e ->> 'service_id') is not null
     and public.document_line_agreed(p_workspace_id, e, e ->> 'price_source', p_returns, p_order, p_currency) is not null;
$function$
