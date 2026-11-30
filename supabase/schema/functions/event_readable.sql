-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.event_readable(p_workspace_id uuid, p_type text, p_actor uuid, p_subject uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.members m
                  where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                    and public.event_readable_by(m.id, p_workspace_id, p_type, p_actor, p_subject));
$function$
