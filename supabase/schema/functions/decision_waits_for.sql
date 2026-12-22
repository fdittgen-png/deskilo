-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.decision_waits_for(p_workspace_id uuid, p_permission text, p_except uuid, p_also text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with held as (
    select h.name, row_number() over (order by h.name = '', h.name, h.member_id) as n
      from public.decision_holders(p_workspace_id, p_permission, p_except, p_also) h)
  select jsonb_build_object(
    'who', coalesce(jsonb_agg(held.name order by held.n) filter (where held.n <= 5 and held.name <> ''), '[]'::jsonb),
    'more', count(*) filter (where held.n > 5 or held.name = ''))
    from held;
$function$
