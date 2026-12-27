-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_remarks_of(p_hits jsonb, p_alike jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  with said as (
    select h ->> 'id' as id, n,
           jsonb_build_object('alike', case h ->> 'reason' when 'name_postal_code' then 'name' else h ->> 'reason' end, 'record_id', h ->> 'id',
                              'kind', h ->> 'kind', 'strength', h ->> 'strength', 'relation', h ->> 'relation') as remark
      from jsonb_array_elements(p_hits) with ordinality x(h, n)
    union all
    select a ->> 'record_id', 1000 + n, a from jsonb_array_elements(p_alike) with ordinality y(a, n)
     where not exists (select 1 from jsonb_array_elements(p_hits) z(h) where h ->> 'id' = a ->> 'record_id')
  )
  select coalesce(jsonb_agg(remark order by n), '[]'::jsonb) from (select * from said order by n limit public.same_person_hit_limit()) s;
$function$
