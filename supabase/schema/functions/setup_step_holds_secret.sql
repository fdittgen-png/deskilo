-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_step_holds_secret(p_step text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce((select (s->>'secret')::boolean from jsonb_array_elements(public.setup_step_catalogue()) s
                    where s->>'id' = p_step), false);
$function$
