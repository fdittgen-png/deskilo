-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_outbox_pause(p_attempts integer)
 RETURNS interval
 LANGUAGE sql
 SET search_path TO ''
AS $function$
  select least(interval '1 minute' * (2 ^ least(greatest(p_attempts, 1) - 1, 12)) * (1 + random() * 0.5),
               interval '6 hours' * (1 - random() * 0.2))
$function$
