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
    -- whom the owner let in may still bring the code of the old server; both rooms are written in one statement, and this runs after it
    if new.user_id is null or not public.business_move_let_in(array[new.id] || public.business_move_records(new.id), new.user_id) then
      perform public.business_move_codes_void(array[new.id]);
    end if;
  end if;
  if new.user_id is not null or new.joined_into is not null then
    update public.business_move_owner_codes set ended_at = now(), ended_how = 'taken'
     where member_id = any (array[new.id] || public.business_move_records(new.id)) and used_at is null and ended_at is null;
  end if;
  return null;
end
$function$
