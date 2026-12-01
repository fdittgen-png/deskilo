-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_time_arg(p_args jsonb, p_key text)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v text := p_args->>p_key;
begin
  if v is null or v !~ '(Z|[+-]\d{2}:\d{2})$' then
    raise exception using errcode = '22023', message = p_key;
  end if;
  return v::timestamptz;
end;
$function$
