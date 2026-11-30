-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_workspace_branding(p_workspace_id uuid, p_branding jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_clean jsonb;
  v_removed text[];
  v_out jsonb;
begin
  if auth.uid() is null
     or not public.has_permission(p_workspace_id, 'workspaceSettings') then
    raise exception 'only workspace settings managers may change the colours' using errcode = 'DKN01';
  end if;
  v_clean := public.branding_clean(p_branding, true);
  select coalesce(array_agg(k), '{}'::text[]) into v_removed
    from jsonb_object_keys(p_branding) k
   where jsonb_typeof(p_branding->k) = 'null';
  update public.workspaces
     set branding = (coalesce(branding, '{}'::jsonb) - v_removed) || v_clean
   where id = p_workspace_id
  returning branding into v_out;
  if v_out is null then raise exception 'unknown workspace'; end if;
  return v_out;
end $function$
