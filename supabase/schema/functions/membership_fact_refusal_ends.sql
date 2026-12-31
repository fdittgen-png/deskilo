-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.membership_fact_refusal_ends()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  new.refused_at := null;
  new.refused_by_installation_id := null;
  new.refusal_id := null;
  new.handled_at := null;
  new.handled_by := null;
  new.handled_note := null;
  return new;
end;
$function$
