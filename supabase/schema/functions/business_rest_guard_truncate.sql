-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_rest_guard_truncate()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if exists (select 1 from public.businesses_at_rest) then
    perform public.refuse('DKR24', jsonb_build_object('reason', 'at_rest'), 'a business is at rest: no table of a business is emptied');
  end if;
  return null;
end
$function$
