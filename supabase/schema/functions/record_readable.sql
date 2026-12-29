-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_readable(p_table text, p_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v boolean;
begin
  execute format('select exists (select 1 from public.%I t where t.id = $1)', p_table) into v using p_id;
  return v;
exception when insufficient_privilege or undefined_table or undefined_column or wrong_object_type then
  return false;
end
$function$
