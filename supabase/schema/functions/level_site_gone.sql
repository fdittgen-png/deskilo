-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.level_site_gone()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  -- not while the whole business is being deleted: its days leave with it
  update public.level_sites set site_name = old.name
   where workspace_id = old.workspace_id and belongs_to = old.id and exists (select 1 from public.workspaces w where w.id = old.workspace_id);
  return old;
end;
$function$
