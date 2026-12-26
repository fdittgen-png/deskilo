-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.grant_workspace_template(p_template_id uuid, p_email text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_email text; v_id uuid;
begin
  -- The ownership check comes FIRST and it is about the TEMPLATE, not
  -- about the row being written. This is the whole point of the
  -- migration.
  if not public.owns_workspace_template(p_template_id) then
    raise exception 'only the owner of a template invites people to it';
  end if;
  perform public.require_feature((select t.owner_workspace_id from public.workspace_templates t where t.id = p_template_id),
                                 'workspaceLibrary');
  v_email := lower(trim(coalesce(p_email, '')));
  if position('@' in v_email) < 2 or char_length(v_email) > 320 then
    raise exception 'that is not an e-mail address';
  end if;
  insert into public.workspace_template_grants (template_id, grantee_email)
  values (p_template_id, v_email)
  on conflict (template_id, grantee_email) do update
     set grantee_email = excluded.grantee_email
  returning id into v_id;
  return v_id;
end $function$
