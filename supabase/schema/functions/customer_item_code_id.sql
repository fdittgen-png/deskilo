-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_item_code_id(p_code jsonb, p_key text, p_default uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
begin
  if not (p_code ? p_key) then return p_default; end if;
  return nullif(p_code ->> p_key, '')::uuid;
exception when invalid_text_representation then
  perform public.stock_config_refuse(p_key, 'malformed');
  return null;
end;
$function$
