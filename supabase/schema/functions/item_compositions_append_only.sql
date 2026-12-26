-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_compositions_append_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'DELETE' then
    if not exists (select 1 from public.workspaces w where w.id = old.workspace_id) then return old; end if;
    if tg_table_name = 'item_compositions' then
      if not exists (select 1 from public.services s where s.id = old.item_id) then return old; end if;
    elsif not exists (select 1 from public.item_compositions c where c.id = old.composition_id) then
      return old;
    end if;
  end if;
  raise exception 'a revision of a composition is never edited or deleted: a change is the next revision' using errcode = 'DKG08';
end;
$function$
