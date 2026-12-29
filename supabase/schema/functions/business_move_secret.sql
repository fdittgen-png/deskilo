-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_secret()
 RETURNS text
 LANGUAGE sql
 SET search_path TO 'public'
AS $function$
  select encode(extensions.gen_random_bytes(20), 'hex')
$function$
