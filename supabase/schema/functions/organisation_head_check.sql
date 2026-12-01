-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.organisation_head_check(p_head uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if exists (select 1 from public.workspaces w
              where w.id = p_head and w.pair_id is not null and w.environment is distinct from 'prod') then
    raise exception 'a development twin is never the head' using errcode = '22023';
  end if;
end;
$function$
