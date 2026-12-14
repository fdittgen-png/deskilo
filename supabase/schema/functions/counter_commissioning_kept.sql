-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_commissioning_kept()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  perform public.refuse('DKL03', '{"reason": "commissioning_kept"}'::jsonb, 'a commissioning record is kept as it was recorded');
  return null;
end;
$function$
