-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.discard_setup_step_draft(p_workspace_id uuid, p_step text, p_expected_version integer)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.setup_step_drafts;
begin
  perform public.mcp_require_native();
  if not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace discards a setup draft'
      using errcode = '42501';
  end if;
  select * into v from public.setup_step_drafts
   where workspace_id = p_workspace_id and step = p_step for update;
  if not found or v.payload is null then
    return false;
  end if;
  if v.version is distinct from p_expected_version then
    raise exception using
      errcode = '40001',
      message = format('setup draft changed: %s is at version %s, the discard expected %s',
                       p_step, v.version, coalesce(p_expected_version::text, 'none'));
  end if;
  update public.setup_step_drafts
     set payload = null, version = v.version + 1, last_request_id = null,
         updated_by = auth.uid(), updated_at = now()
   where id = v.id;
  return true;
end;
$function$
