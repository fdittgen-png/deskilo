-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_journal_unsigned_v1(p_limit integer DEFAULT 100, p_skip uuid[] DEFAULT '{}'::uuid[])
 RETURNS TABLE(entry_id uuid, workspace_id uuid, hash text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select e.id, e.workspace_id, e.hash from public.counter_journal_entries e
    left join public.counter_journal_tries t on t.entry_id = e.id
   where e.signature = '' and not public.business_at_rest(e.workspace_id) and not (e.workspace_id = any (coalesce(p_skip, '{}')))
   order by coalesce(t.tried_at, e.created_datetime), e.position limit greatest(1, least(coalesce(p_limit, 100), 1000))
$function$
