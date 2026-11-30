-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_runtime_epoch_mismatch()
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_presented text;
begin
  begin
    v_presented := nullif(current_setting('request.headers', true), '')::jsonb->>'x-deskilo-mcp-epoch';
  exception when others then
    return true;
  end;
  if v_presented is null then
    return false;
  end if;
  return v_presented !~ '^[1-9][0-9]{0,8}$'
      or v_presented::integer is distinct from (select epoch from public.mcp_runtime);
end;
$function$
