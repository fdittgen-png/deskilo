-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_lines_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_state text;
begin
  select d.state into v_state from public.purchase_documents d
   where d.id = coalesce(new.purchase_id, old.purchase_id);
  -- No parent left: the document is being deleted with its workspace.
  if v_state is not null and v_state <> 'draft' then
    raise exception 'the lines of a submitted purchase are frozen';
  end if;
  return coalesce(new, old);
end;
$function$
