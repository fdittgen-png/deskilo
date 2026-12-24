-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.document_lines_complete(p_workspace_id uuid, p_lines jsonb)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_missing constant text[] := public.document_lines_missing(p_workspace_id, p_lines);
begin
  if cardinality(v_missing) > 0 then
    raise exception 'the document is not complete' using errcode = 'DKQ06', detail = array_to_string(v_missing, ',');
  end if;
end;
$function$
