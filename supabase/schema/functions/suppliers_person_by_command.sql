-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.suppliers_person_by_command()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.person_id is distinct from (case when tg_op = 'UPDATE' then old.person_id end)
     and coalesce(current_setting('deskilo.party_link', true), '') <> 'on' then
    raise exception 'a supplier is linked to a person through the link command' using errcode = 'DKU09',
      detail = jsonb_build_object('reason', 'link_elsewhere')::text;
  end if;
  return new;
end;
$function$
