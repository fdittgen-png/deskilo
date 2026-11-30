-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.public_person_card_sync()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_table_name = 'profiles' then
    perform public.refresh_public_person_card(coalesce(new.id, old.id));
  else
    perform public.refresh_public_person_card(coalesce(new.user_id, old.user_id));
  end if;
  return null;
end;
$function$
