-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_level_arguments()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['workspace_id', 'request_id', 'preset']
         || array(select p->>'process' from jsonb_array_elements(public.setup_level_catalogue()->'processes') p)
         -- #3704 each addition by its id, true or false
         || array(select a->>'addition' from jsonb_array_elements(public.setup_level_catalogue()->'additions') a);
$function$
