-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.posted_rows_no_truncate()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_holds boolean;
begin
  execute format('select exists (select 1 from %I.%I)', tg_table_schema, tg_table_name) into v_holds;
  if v_holds then
    raise exception 'posted documents are never emptied in one statement (%)', tg_table_name using errcode = 'DKL03';
  end if;
  return null;
end;
$function$
