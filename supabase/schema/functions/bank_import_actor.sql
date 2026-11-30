-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_import_actor(p_workspace_id uuid, p_permission text)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
begin
  -- One sentence for every caller turned away before the space is read:
  -- signed out, an assistant's token, or no active membership. It says
  -- nothing about what exists in the space.
  if auth.uid() is not null and not public.mcp_is_delegated() then
    select m.id into v_me from public.members m
     where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  end if;
  if v_me is null then
    raise exception 'you may not do this for the bank statements' using errcode = '42501';
  end if;
  if not public.feature_effective(p_workspace_id, 'bankImport') then
    raise exception 'bank statements are switched off in this space' using errcode = '0A000';
  end if;
  if p_permission = 'read' then
    if not public.bank_statement_reader(p_workspace_id) then
      raise exception 'you may not read the bank statements' using errcode = '42501';
    end if;
  elsif not public.has_permission(p_workspace_id, p_permission) then
    raise exception 'you may not do this for the bank statements' using errcode = '42501';
  end if;
  return v_me;
end;
$function$
