-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_lines_archived_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_new text[] := public.document_line_units(new.lines);
  v_old text[] := case when tg_op = 'UPDATE' then public.document_line_units(old.lines) else '{}'::text[] end;
begin
  if public.unit_archived_among(new.workspace_id, array(select unnest(v_new) except select unnest(v_old))) is not null then
    perform public.stock_config_refuse('lines', 'unit_archived');
  end if;
  return new;
end;
$function$
