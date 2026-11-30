-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_config_whole(p_obj jsonb, p_key text, p_field text, p_default bigint)
 RETURNS bigint
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v numeric := public.stock_config_number(p_obj, p_key, p_field, p_default);
begin
  if v is not null and v <> trunc(v) then perform public.stock_config_refuse(p_field, 'malformed'); end if;
  return v::bigint;
exception when numeric_value_out_of_range then
  perform public.stock_config_refuse(p_field, 'malformed');
  return null;
end;
$function$
