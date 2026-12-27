-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.people_told_apart_lift()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  if tg_table_name = 'client_record_disposals' then v_id := new.member_id; else v_id := old.id; end if;
  delete from public.people_told_apart where one_id = v_id or other_id = v_id;
  return null;
end;
$function$
