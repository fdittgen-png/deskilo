-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_records_hold(p_table text, p_condition text, p_rooms uuid[])
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v boolean;
begin
  execute format('select exists (select 1 from public.%I where %s)', p_table, p_condition) into v using p_rooms;
  return v;
end
$function$
