-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.offices_area_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'UPDATE' and new.area_kind is distinct from old.area_kind then
    raise exception 'the kind of an area cannot change';
  end if;
  if tg_op = 'INSERT' and new.area_kind = 'parking'
     and not public.resource_kind_enabled(new.workspace_id, 'parking') then
    raise exception 'the % feature is off', public.resource_kind_feature('parking')
      using errcode = '42501';
  end if;
  return new;
end;
$function$
