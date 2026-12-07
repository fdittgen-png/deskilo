-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.places_meet(p_node_kind text, p_node uuid, p_place_kind text, p_place uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.place_chain(p_node_kind, p_node) c where c.id = p_place)
      or exists (select 1 from public.place_chain(p_place_kind, p_place) c where c.id = p_node)
$function$
