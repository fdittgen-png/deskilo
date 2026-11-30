-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.protect_enrolled_installation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if tg_op = 'DELETE' then
    raise exception 'an enrolment is revoked, never forgotten' using errcode = '55000';
  end if;
  if new.installation_id <> old.installation_id then
    raise exception 'an enrolled installation keeps its id' using errcode = '55000';
  end if;
  return new;
end;
$function$
