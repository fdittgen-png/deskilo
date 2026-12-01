-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_search_fold(p_text text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select translate(lower(coalesce(p_text, '')),
    'àáâäãçèéêëìíîïñòóôöõùúûüýÿ', 'aaaaaceeeeiiiinooooouuuuyy');
$function$
