-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.decision_people_json(p_members uuid[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with held as (
    select h.name, row_number() over (order by h.name = '', h.name, h.id) as n
      from (select m.id, public.account_display_name(m.user_id) as name
              from public.members m
             where m.status = 'active' and m.user_id is not null and m.id = any(p_members)) h)
  select jsonb_build_object(
    'who', coalesce(jsonb_agg(held.name order by held.n) filter (where held.n <= 5 and held.name <> ''), '[]'::jsonb),
    'more', count(*) filter (where held.n > 5 or held.name = ''))
    from held;
$function$
