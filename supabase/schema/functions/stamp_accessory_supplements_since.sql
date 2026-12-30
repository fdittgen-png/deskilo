-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stamp_accessory_supplements_since()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_old boolean := public.feature_effective_in(old.feature_flags, 'accessorySupplements');
  v_new boolean := public.feature_effective_in(new.feature_flags, 'accessorySupplements');
begin
  if v_new and not v_old then
    new.accessory_supplements_since := public.business_now(new.id);
  elsif v_old and not v_new then
    new.accessory_supplements_since := null;
  end if;
  return new;
end;
$function$
