-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_group_business_default(p_workspace_id uuid, p_param text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v jsonb;
begin
  if p_param = 'tag_mode' then
    return public.setting_value_core(p_workspace_id, 'stock.group_default_tag_mode');
  elsif p_param = 'count_every_days' then
    v := public.setting_value_core(p_workspace_id, 'stock.group_default_count_days');
    return case when v is null or v = '0'::jsonb then null else v end;
  elsif p_param = 'price_rounding' then
    return public.setting_value_core(p_workspace_id, 'stock.price_rounding');
  end if;
  return null;
end;
$function$
