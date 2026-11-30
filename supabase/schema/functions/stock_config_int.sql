-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_config_int(p_obj jsonb, p_key text, p_field text)
 RETURNS integer
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
begin
  if not (p_obj ? p_key) or p_obj -> p_key = 'null'::jsonb or p_obj ->> p_key = '' then return null; end if;
  return (p_obj ->> p_key)::int;
exception when others then
  perform public.stock_config_refuse(p_field, 'malformed');
  return null;
end;
$function$
