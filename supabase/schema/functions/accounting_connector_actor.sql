-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accounting_connector_actor(p_workspace_id uuid, p_permission text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
begin
  if auth.uid() is null then raise exception 'not signed in' using errcode = '42501'; end if;
  -- An assistant's delegated token never connects the books (mcp_require_native).
  if public.mcp_is_delegated() then
    raise exception 'an assistant may not do this for the books' using errcode = '42501';
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then raise exception 'not an active member' using errcode = '42501'; end if;
  if not public.capability_admits(p_workspace_id, 'accountingConnectors') then
    raise exception 'accounting connections are switched off in this space' using errcode = '0A000';
  end if;
  if p_permission = 'read' then
    if not public.accounting_reader(p_workspace_id) then
      raise exception 'you may not read the accounting transfers' using errcode = '42501';
    end if;
  elsif not public.has_permission(p_workspace_id, p_permission) then
    raise exception 'you may not do this for the books' using errcode = '42501';
  end if;
  return v_me;
end;
$function$
