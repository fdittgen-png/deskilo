-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.create_managed_member(p_workspace_id uuid, p_identity jsonb, p_access jsonb DEFAULT '{}'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_identity jsonb;
  v_id uuid;
  v_defaults jsonb;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if not public.has_permission(p_workspace_id, 'manageMembers') then
    raise exception 'only admins may add managed profiles' using errcode = 'DKN01';
  end if;
  v_identity := public.managed_identity_clean(p_identity);
  if public.managed_identity_name(v_identity) = '' then
    raise exception 'a managed profile needs a name';
  end if;
  -- `delegated` is stamped HERE, when the admin creates the row, not
  -- when the person claims it. Somebody handed a profile still reads as
  -- delegated afterwards, which is the fact worth keeping — `claimed_at`
  -- says when, `origin` says how.
  select coalesce(billing_rules->'new_member_defaults', '{}'::jsonb)
    into v_defaults from public.workspaces where id = p_workspace_id;
  insert into public.members
    (workspace_id, user_id, is_admin, status, managed_identity, managed_by,
     managed_access, managed_name, origin, subscription_pct, overage_policy)
  values (p_workspace_id, null, false, 'active',
          public.managed_identity_public(v_identity), auth.uid(),
          coalesce(p_access, '{}'::jsonb),
          public.managed_identity_name(v_identity), 'delegated',
          coalesce((v_defaults->>'subscription_pct')::int, 100),
          coalesce(v_defaults->>'overage_policy', 'blocked'))
  returning id into v_id;
  update public.members set member_number = public.next_document_number(p_workspace_id, 'member')
    where id = v_id and member_number = '';
  insert into public.managed_identities (member_id, workspace_id, identity)
  values (v_id, p_workspace_id, v_identity);
  insert into public.data_access_log
    (workspace_id, actor_member_id, subject_member_id, category)
  select p_workspace_id, me.id, v_id, 'profile' from public.members me
   where me.workspace_id = p_workspace_id and me.user_id = auth.uid();
  return v_id;
end;
$function$
