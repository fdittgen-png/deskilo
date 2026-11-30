-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_kinds_profile_check()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_key text;
  v_value jsonb;
begin
  for v_key, v_value in select * from jsonb_each(new.feature_profile) loop
    if not (public.feature_registry() ? v_key) then
      raise exception 'business kind %: unknown feature %', new.code, v_key
        using errcode = '22023';
    end if;
    if jsonb_typeof(v_value) <> 'boolean' then
      raise exception 'business kind %: feature % needs true or false', new.code, v_key
        using errcode = '22023';
    end if;
  end loop;
  return new;
end;
$function$
