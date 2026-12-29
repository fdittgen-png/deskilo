-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_pass_good(p_pass text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v uuid;
begin
  select p.operator into v from public.business_move_passes p
   where p.pass_print = public.business_move_print(p_pass) and p.until > now()
     and exists (select 1 from public.platform_admins a where a.user_id = p.operator);
  perform set_config('deskilo.move_operator', coalesce(v::text, ''), true);
  return v is not null;
end
$function$
