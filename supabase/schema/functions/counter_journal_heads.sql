-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_heads(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(h.stream, jsonb_build_object('position', h.position, 'hash', h.hash)), '{}'::jsonb)
    from (select distinct on (e.stream) e.stream, e.position, e.hash from public.counter_journal_entries e
           where e.workspace_id = p_workspace_id order by e.stream, e.position desc) h
$function$
