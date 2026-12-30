-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unit_convert(p_workspace_id uuid, p_item_id uuid, p_from text, p_to text, p_quantity numeric)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_num bigint;
  v_den bigint;
begin
  select f.num, f.den into v_num, v_den from public.unit_factor(p_workspace_id, p_item_id, p_from, p_to) f;
  if v_num is null then
    raise exception 'no conversion from % to % is defined for this item', p_from, p_to using errcode = 'DKG02';
  end if;
  return public.unit_quantity(p_quantity, v_num, v_den);
end;
$function$
