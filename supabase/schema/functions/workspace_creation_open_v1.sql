-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_creation_open_v1()
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then
    raise exception 'not authenticated' using errcode = 'DKN01';
  end if;
  return case
    when public.setting_value(null, 'instance.new_businesses') = '"closed"'::jsonb then 'closed'
    when public.instance_business_count() >= (public.setting_value(null, 'instance.max_businesses') #>> '{}')::integer then 'full'
    else 'open'
  end;
end;
$function$
