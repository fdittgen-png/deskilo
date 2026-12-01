-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_sample_data_stays_test()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.environment = 'prod' and old.environment is distinct from 'prod'
     and exists (select 1 from public.sample_data_batches b
                  where b.workspace_id = new.id and b.cleared_at is null) then
    raise exception 'clear the sample data before declaring this space production'
      using errcode = '55000';
  end if;
  return new;
end;
$function$
