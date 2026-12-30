-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_moment_stamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_moment timestamptz := public.business_now(new.workspace_id);
begin
  -- a moment that comes along, as with the rows of a business that moves here, stays
  if new.happened_at is null and v_moment <> now() then new.happened_at := v_moment; end if; -- real time: the column stays empty
  return new;
end
$function$
