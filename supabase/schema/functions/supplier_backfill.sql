-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_backfill(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  r record;
  n int := 0;
begin
  for r in
    select i.id from public.einvoice_inbox i
     where i.supplier_id is null and (p_workspace_id is null or i.workspace_id = p_workspace_id)
     order by i.workspace_id, i.issue_date, i.id
  loop
    if public.supplier_link_source('einvoice_inbox', r.id) <> 'skipped' then n := n + 1; end if;
  end loop;
  return n;
end;
$function$
