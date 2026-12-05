-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_selling_place(p_workspace_id uuid, p_till_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_place uuid;
  v_code text;
begin
  if p_till_id is not null then
    select t.selling_place_id into v_place from public.counter_tills t
     where t.id = p_till_id and t.workspace_id = p_workspace_id;
    if v_place is not null then
      return v_place;
    end if;
  end if;
  v_code := coalesce(nullif(btrim(public.setting_value(p_workspace_id, 'counter.selling_place') #>> '{}'), ''), 'MAIN');
  select sl.id into v_place from public.stock_locations sl
   where sl.workspace_id = p_workspace_id and sl.code = v_code
   order by sl.created_datetime, sl.id limit 1;
  return v_place;
end
$function$
