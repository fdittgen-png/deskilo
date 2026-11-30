-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_workspace_favorite_ref_v1(p_ref text, p_on boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := auth.uid();
  v_local uuid;
  v_held boolean;
begin
  perform public.mcp_require_native();
  if p_ref is null or not public.workspace_network_ref_valid(p_ref) then
    raise exception 'malformed workspace reference' using errcode = '22023';
  end if;
  -- null for another installation; 22023 for an unknown reference here.
  v_local := public.local_workspace_of_ref(p_ref);
  v_held := exists (select 1 from public.workspace_favorites f
                     where f.user_id = v_me and f.workspace_network_id = p_ref);
  if not (coalesce(p_on, true) is false and v_held) then
    if (case when v_local is not null
             then not (public.is_member_of(v_local)
                       or exists (select 1 from public.workspaces w
                                   where w.id = v_local and w.visibility_set_at is not null))
             else not public.membership_fact_in_force(
                        v_me, p_ref, array['active', 'paused', 'pending']::text[])
        end) then
      raise exception 'no relationship with this workspace' using errcode = '42501';
    end if;
  end if;
  if coalesce(p_on, true) then
    if v_local is not null then
      insert into public.workspace_favorites (user_id, workspace_id)
      values (v_me, v_local)
      on conflict do nothing;
    else
      insert into public.workspace_favorites (user_id, workspace_network_id)
      values (v_me, p_ref)
      on conflict do nothing;
    end if;
  else
    delete from public.workspace_favorites
     where user_id = v_me and workspace_network_id = p_ref;
  end if;
  return jsonb_build_object(
    'network_id', p_ref,
    'is_favorite', exists (select 1 from public.workspace_favorites f
                            where f.user_id = v_me and f.workspace_network_id = p_ref));
end;
$function$
