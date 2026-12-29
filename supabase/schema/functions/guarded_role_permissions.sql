-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.guarded_role_permissions(p_workspace_id uuid, p_incoming jsonb, p_current jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_next jsonb;
  v_added text[];
begin
  if p_incoming is null then return p_current; end if;
  v_next := public.role_matrix_in_form(p_incoming);
  if v_next is distinct from p_current then
    if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageRoles') then
      raise exception 'only somebody who manages the roles changes what a role may do' using errcode = 'DKN01';
    end if;
    select array_agg(x) into v_added from unnest(array['co_owner', 'admin', 'member']) r,
      unnest(public.rights_beyond(public.role_rights_in(v_next, r), public.role_rights_in(p_current, r))) x;
    perform public.require_rights_handed_on((public.my_active_member(p_workspace_id)).id, v_added);
  end if;
  return v_next;
end
$function$
