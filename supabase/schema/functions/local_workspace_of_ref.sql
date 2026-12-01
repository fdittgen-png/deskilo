-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.local_workspace_of_ref(p_ref text)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_id uuid;
begin
  if p_ref is null then return null; end if;
  if not public.workspace_network_ref_valid(p_ref) then
    raise exception 'malformed workspace reference' using errcode = '22023';
  end if;
  if split_part(p_ref, ':', 1) <> public.installation_id()::text then
    return null;
  end if;
  select w.id into v_id from public.workspaces w where w.network_id = p_ref;
  if v_id is null then
    raise exception 'unknown workspace reference' using errcode = '22023';
  end if;
  return v_id;
end;
$function$
