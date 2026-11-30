-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.analytics_seat_changed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_table_name = 'seats' then
    perform public.analytics_seat_reopen(coalesce(new.id, old.id));
  elsif tg_table_name = 'desks' then
    perform public.analytics_seat_reopen(s.id)
       from public.seats s where s.desk_id = new.id;
  elsif tg_table_name = 'offices' then
    perform public.analytics_seat_reopen(s.id)
       from public.seats s join public.desks d on d.id = s.desk_id
      where d.office_id = new.id;
  end if;
  return null;
end
$function$
