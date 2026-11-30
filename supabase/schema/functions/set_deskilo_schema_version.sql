-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_deskilo_schema_version(p_version integer)
 RETURNS void
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if p_version is null or p_version <= 0 then
    raise exception 'schema version must be a positive migration number, got %', p_version;
  end if;
  insert into public.deskilo_schema_version (id, version, updated_at)
  values (true, p_version, now())
  on conflict (id) do update
    set version = greatest(public.deskilo_schema_version.version, excluded.version),
        updated_at = case
          when excluded.version > public.deskilo_schema_version.version then now()
          else public.deskilo_schema_version.updated_at
        end;
end;
$function$
