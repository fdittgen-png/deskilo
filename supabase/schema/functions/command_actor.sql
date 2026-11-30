-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.command_actor(p_workspace_id uuid, p_permission text, p_feature text DEFAULT NULL::text, p_refusal text DEFAULT 'not allowed'::text, p_off_refusal text DEFAULT 'the feature is off'::text, p_off_code text DEFAULT 'DKN01'::text)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception '%', p_refusal using errcode = 'DKN01';
  end if;
  select id into v_me from public.members
   where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_me is null or not public.has_permission(p_workspace_id, p_permission) then
    raise exception '%', p_refusal using errcode = 'DKN01';
  end if;
  if p_feature is not null and not public.feature_effective(p_workspace_id, p_feature) then
    raise exception '%', p_off_refusal using errcode = p_off_code;
  end if;
  return v_me;
end;
$function$
