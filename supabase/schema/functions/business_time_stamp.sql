-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_time_stamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_moment timestamptz := public.business_now(new.workspace_id);
  v_col text;
begin
  if v_moment = now() then return new; end if; -- real time: the business has no chosen date
  foreach v_col in array tg_argv loop
    -- Only what this transaction took from the clock of the server: a moment that was handed in stays as it is.
    if (to_jsonb(new) ->> v_col)::timestamptz between now() and clock_timestamp() then -- real time: the default of the column
      new := jsonb_populate_record(new, jsonb_build_object(v_col, v_moment));
    end if;
  end loop;
  return new;
end
$function$
