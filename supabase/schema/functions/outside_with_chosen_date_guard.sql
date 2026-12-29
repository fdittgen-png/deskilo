-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.outside_with_chosen_date_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- Held, so that a date chosen at the same time waits and then finds the live connection.
  if tg_table_name = 'counter_tse_connections' then
    if to_jsonb(new) ->> 'environment' is distinct from 'live' then return new; end if;
    perform 1 from public.workspaces w where w.id = new.workspace_id for no key update;
  end if;
  perform public.refuse_outside_with_chosen_date(new.workspace_id, tg_argv[0]);
  return new;
end
$function$
