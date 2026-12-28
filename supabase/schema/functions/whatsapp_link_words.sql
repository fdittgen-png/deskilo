-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_link_words(p_workspace_id uuid)
 RETURNS SETOF text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
select distinct x from public.workspace_whatsapp_groups g, unnest(array[g.link, public.whatsapp_link_code(g.link)]) x
   where g.workspace_id = p_workspace_id and char_length(x) >= 4
$function$
