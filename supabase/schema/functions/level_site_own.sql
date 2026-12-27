-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.level_site_own()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.belongs_to is not null
     and not exists (select 1 from public.sites s where s.id = new.belongs_to and s.workspace_id = new.workspace_id) then
    perform public.refuse('DKN04', '{"reason": "site_unknown"}'::jsonb, 'site is not in this workspace');
  end if;
  return new;
end;
$function$
