-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_moment_again()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_moment timestamptz := public.business_now(new.workspace_id);
begin
  new.happened_at := case when v_moment <> now() then v_moment end; -- real time: the column is empty again
  return new;
end
$function$
