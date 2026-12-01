-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_cursor_position(p_cursor text, p_operation text, p_workspace_id uuid)
 RETURNS TABLE(at timestamp with time zone, id uuid)
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v jsonb;
begin
  if p_cursor is null then return; end if;
  begin
    v := convert_from(decode(p_cursor, 'base64'), 'UTF8')::jsonb;
  exception when others then
    raise exception using errcode = '22023', message = 'cursor';
  end;
  if v->>'o' is distinct from p_operation or (v->>'w')::uuid is distinct from p_workspace_id then
    raise exception using errcode = '22023', message = 'cursor';
  end if;
  return query select (v->>'a')::timestamptz, (v->>'i')::uuid;
end;
$function$
