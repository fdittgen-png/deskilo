-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.file_at_rest(p_bucket text, p_name text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_business uuid := public.file_business(p_bucket, p_name);
begin
  if v_business is null or not coalesce(public.is_member_of(v_business), false) then return false; end if;
  return public.file_business_rests(v_business) <> 'awake';
end
$function$
