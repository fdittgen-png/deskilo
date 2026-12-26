-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_terms_change(p_old jsonb, p_new jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select jsonb_build_object('net_cents_before', p_old -> 'net_cents',
           'dates', (p_old - array['lines', 'net_cents', 'reference', 'currency']) <> (p_new - array['lines', 'net_cents', 'reference', 'currency']),
           'added', coalesce(jsonb_agg(n.e -> 'id' order by n.i) filter (where o.e is null), '[]'),
           'removed', coalesce(jsonb_agg(o.e -> 'id' order by o.i) filter (where n.e is null), '[]'),
           'changed', coalesce(jsonb_agg(n.e -> 'id' order by n.i) filter (where o.e <> n.e), '[]'))
    from (select e, i from jsonb_array_elements(p_old -> 'lines') with ordinality x(e, i)) o
    full join (select e, i from jsonb_array_elements(p_new -> 'lines') with ordinality x(e, i)) n on n.e ->> 'id' = o.e ->> 'id';
$function$
