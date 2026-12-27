-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_matched(p_matches jsonb, p_side text, p_terms jsonb, p_other jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select p_terms || jsonb_build_object('lines', (select jsonb_agg(l.e || case when m.id is null then '{}' else jsonb_build_object('match', m.id) end order by l.i)
    from jsonb_array_elements(p_terms -> 'lines') with ordinality l(e, i)
    left join lateral (select case p_side when 'seller' then x.purchase ->> 'id' else x.sale ->> 'id' end as id
      from public.interworkspace_paired(p_matches, case p_side when 'seller' then p_terms else p_other end, case p_side when 'seller' then p_other else p_terms end) x
      where l.e ->> 'id' = case p_side when 'seller' then x.sale ->> 'id' else x.purchase ->> 'id' end) m on true));
$function$
