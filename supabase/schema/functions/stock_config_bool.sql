-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_config_bool(p_obj jsonb, p_key text, p_field text, p_default boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
begin
  if not (p_obj ? p_key) or p_obj -> p_key = 'null'::jsonb then return p_default; end if;
  return (p_obj ->> p_key)::boolean;
exception when others then
  perform public.stock_config_refuse(p_field, 'malformed');
  return null;
end;
$function$
