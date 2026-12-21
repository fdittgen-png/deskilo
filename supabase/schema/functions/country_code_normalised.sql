-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.country_code_normalised()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_new jsonb := to_jsonb(new);
  v_set jsonb := '{}'::jsonb;
  v_col text;
  v_code text;
begin
  foreach v_col in array tg_argv loop
    continue when jsonb_typeof(v_new -> v_col) is distinct from 'string';
    v_code := upper(btrim(v_new ->> v_col, E' \t\r\n'));
    if v_code is distinct from v_new ->> v_col then
      v_set := v_set || jsonb_build_object(v_col, v_code);
    end if;
  end loop;
  if v_set <> '{}'::jsonb then
    new := jsonb_populate_record(new, v_set);
  end if;
  return new;
end;
$function$
