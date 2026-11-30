-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_reorder_quantity(p_obj jsonb, p_key text, p_default numeric)
 RETURNS numeric
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v text;
begin
  if not (p_obj ? p_key) then return p_default; end if;
  v := nullif(btrim(coalesce(p_obj ->> p_key, '')), '');
  if v is null then return null; end if;
  if v !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' then
    perform public.stock_config_refuse(p_key, 'quantity_invalid');
  end if;
  return v::numeric;
end;
$function$
