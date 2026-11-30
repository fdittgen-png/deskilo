-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_workspace_code(p_workspace_id uuid, p_code text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_code text;
begin
  if not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only owners may change the workspace ID' using errcode = 'DKN01';
  end if;
  v_code := upper(trim(p_code));
  if v_code !~ '^[A-Z0-9]{4,20}$' then
    raise exception 'workspace ID must be 4-20 letters or digits';
  end if;
  if exists (select 1 from public.invitations where code = v_code) then
    raise exception 'workspace ID already taken';
  end if;
  begin
    update public.workspaces set invite_code = v_code where id = p_workspace_id;
  exception when unique_violation then
    raise exception 'workspace ID already taken';
  end;
  return v_code;
end;
$function$
