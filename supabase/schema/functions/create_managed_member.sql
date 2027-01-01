-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_managed_member(p_workspace_id uuid, p_identity jsonb, p_access jsonb DEFAULT '{}'::jsonb, p_share integer DEFAULT NULL::integer, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_identity jsonb;
  v_id uuid;
  v_share int := coalesce(p_share, 0);
  v_done jsonb;
begin
  if auth.uid() is null then raise exception 'not authenticated' using errcode = 'DKN01'; end if;
  if not public.has_permission(p_workspace_id, 'manageMembers') then
    raise exception 'only admins may add managed profiles' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'managedProfiles');
  if public.managed_access_names_somebody(p_access) then
    perform public.require_feature(p_workspace_id, 'managedProfileAccess');
  end if;
  if p_request_id is not null then
    v_done := public.command_request_begin(p_workspace_id, p_request_id, 'create_managed_member',
      md5(jsonb_build_array(auth.uid(), p_identity, coalesce(p_access, '{}'::jsonb), v_share)::text));
    if v_done is not null then return (v_done ->> 'id')::uuid; end if;
  end if;
  if v_share < 0 or v_share > 100 then
    raise exception 'pct out of range' using errcode = 'DKN02', detail = 'share';
  end if;
  v_identity := public.managed_identity_clean(p_identity);
  if public.managed_identity_name(v_identity) = '' then
    raise exception 'a managed profile needs a name' using errcode = 'DKN02', detail = 'name';
  end if;
  -- `delegated` is stamped HERE, when the admin creates the row, not
  -- when the person claims it. Somebody handed a profile still reads as
  -- delegated afterwards, which is the fact worth keeping — `claimed_at`
  -- says when, `origin` says how.
  insert into public.members
    (workspace_id, user_id, is_admin, status, managed_identity, managed_by,
     managed_access, managed_name, origin, subscription_pct, overage_policy)
  values (p_workspace_id, null, false, 'active',
          public.managed_identity_public(v_identity), auth.uid(),
          coalesce(p_access, '{}'::jsonb),
          public.managed_identity_name(v_identity), 'delegated',
          0, public.new_member_overage(p_workspace_id, 0))
  returning id into v_id;
  update public.members set member_number = public.next_document_number(p_workspace_id, 'member')
    where id = v_id and member_number = '';
  insert into public.managed_identities (member_id, workspace_id, identity)
  values (v_id, p_workspace_id, v_identity);
  insert into public.data_access_log
    (workspace_id, actor_member_id, subject_member_id, category)
  select p_workspace_id, me.id, v_id, 'profile' from public.members me
   where me.workspace_id = p_workspace_id and me.user_id = auth.uid();
  -- the plan picked, through the one way a plan changes; "pay as they go" is only given with a plan that holds
  if v_share > 0 and not (public.request_subscription_change(v_id, v_share) ->> 'pending')::boolean then
    update public.members set overage_policy = public.new_member_overage(p_workspace_id, subscription_pct) where id = v_id;
  end if;
  if p_request_id is not null then
    perform public.command_request_end(p_workspace_id, p_request_id, jsonb_build_object('id', v_id));
  end if;
  return v_id;
end;
$function$
