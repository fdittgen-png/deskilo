-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_values_since()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_moment timestamptz := public.business_now(new.workspace_id);
begin
  -- A row that comes from another server, or from a real day, keeps what it says.
  if tg_op = 'INSERT' and (new.values_since is not null or new.brought_at <> v_moment) then return new; end if;
  new.values_since := case when v_moment <> now() then now() end; -- real time: people's data is kept for real days
  return new;
end
$function$
