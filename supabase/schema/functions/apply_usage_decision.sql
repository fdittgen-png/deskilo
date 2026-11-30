-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_usage_decision()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.status = old.status then return new; end if;
  if new.type = 'usage_correction' and new.status = 'confirmed' then
    perform public.apply_usage_correction(
      (new.payload->>'record_id')::uuid, new.id);
  elsif new.type = 'usage_record_delete' and new.status = 'confirmed' then
    delete from public.usage_records
     where id = (new.payload->>'record_id')::uuid;
  end if;
  return new;
end;
$function$
