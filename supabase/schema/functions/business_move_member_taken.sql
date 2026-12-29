-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_move_member_taken()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.user_id is not null or exists (select 1 from public.members m where m.id = new.joined_into and m.user_id is not null) then
    perform public.business_move_codes_void(array[new.id]);
  end if;
  return null;
end
$function$
