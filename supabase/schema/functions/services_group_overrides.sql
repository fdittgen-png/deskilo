-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.services_group_overrides()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_param text;
begin
  if new.group_id is null or new.group_id is distinct from old.group_id
     or coalesce(current_setting('deskilo.item_groups_writing', true), '') = 'on' then
    return new;
  end if;
  foreach v_param in array array['tracking', 'shelf_life_days', 'inventory_unit', 'supply_class'] loop
    if to_jsonb(new) -> v_param is distinct from to_jsonb(old) -> v_param and not (v_param = any (new.group_overrides)) then
      new.group_overrides := new.group_overrides || v_param;
    end if;
  end loop;
  return new;
end;
$function$
