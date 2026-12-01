-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.app_availability_receipts_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  perform public.refuse('DKY02', jsonb_build_object('receipt', old.id), 'an availability receipt is never changed or deleted');
  return null;
end;
$function$
