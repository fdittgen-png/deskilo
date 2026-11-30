-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_workspace_field_retention(p_workspace_id uuid, p_key text, p_basis text, p_retain_days integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_definition uuid;
begin
  if auth.uid() is null or not public.is_owner_of(p_workspace_id) then
    raise exception 'only an owner documents a retention hold';
  end if;
  select d.id into v_definition
    from public.workspace_field_definitions d
   where d.workspace_id = p_workspace_id and d.key = p_key;
  if v_definition is null then
    raise exception 'no question % in this workspace', p_key;
  end if;
  if p_basis is null then
    delete from public.workspace_field_retention_holds
     where definition_id = v_definition;
    return;
  end if;
  if char_length(btrim(p_basis)) not between 10 and 500 then
    raise exception 'a retention hold names its legal basis in 10 to 500 characters';
  end if;
  if p_retain_days is null or p_retain_days not between 1 and 3650 then
    raise exception 'a retention hold lasts between 1 and 3650 days';
  end if;
  insert into public.workspace_field_retention_holds
    (workspace_id, definition_id, basis, retain_days)
  values (p_workspace_id, v_definition, btrim(p_basis), p_retain_days)
  on conflict (definition_id) do update
    set basis = excluded.basis, retain_days = excluded.retain_days;
end $function$
