-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_plan_same(p_a jsonb, p_b jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when coalesce(p_a->>'name', '') <> '' then p_a->>'name' = coalesce(p_b->>'name', '')
              else coalesce(p_b->>'name', '') = '' and p_a->'x' = p_b->'x' and p_a->'y' = p_b->'y' end;
$function$
