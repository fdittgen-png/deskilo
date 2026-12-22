-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no signature an app calls changes. An app of the last release switches a right as before, and the role's other rights
--  now stay as its page shows them.)
--
-- Switching one right of a role changes that right and leaves the others as they are.
--
--   * role_default_permissions holds the usual rights of a role: what it holds while nothing is stored for it in
--     workspaces.role_permissions. The administrators have a list, the co-owners everything, the members nothing.
--   * has_permission_raw, member_permission_raw and role_holds read them from there. What a person holds is the same as
--     before. role_holds, which asks about a role instead of a person, now knows six rights of the administrators that the
--     two others knew already; its callers ask only whether a role enters the production side and what the members hold.
--   * set_role_permission and apply_role_permission_delta start from the stored list, or from the usual rights when the
--     role has none. The read and the write stay one statement on the live row, so two switches at once both hold.
--   * An unknown role, right or business is refused as before, now with a code the app reads.
--   * A list that is stored already is left as it is.

-- ── the usual rights ────────────────────────────────────────────────────────────────────────────────────────────────
-- The rights [p_role] holds while the business stored nothing for it. The co-owners also hold viewPay, which the server
-- asks for and the catalogue does not offer yet: without it here, a first switch would take it from them. Any other role
-- than these two starts with none; an owner holds everything without being asked here.
create function public.role_default_permissions(p_role text)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_role
    when 'co_owner' then public.role_permission_catalog() || array['viewPay']
    when 'admin' then array[
      'manageMembers','manageDocuments','manageServices','approveExpenses',
      'viewFinances','viewNegotiations','manageNegotiations','paymentTermsEdit',
      'manageSites','manageReservations','operateKiosk','exportData','viewPersonalData',
      'deployToDev','accessProd','viewAnalytics','configureTill','overrideTillPrice',
      'approveCounterDiscounts','viewRoster','checkInSessions']
    else array[]::text[] end;
$function$;
revoke execute on function public.role_default_permissions(text) from public, anon, authenticated;

-- ── who holds a right ───────────────────────────────────────────────────────────────────────────────────────────────
-- Whether the caller holds [perm] in the business [ws], by their base role or a role the business defined.
-- restates 1097
create or replace function public.has_permission_raw(ws uuid, perm text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.members m join public.workspaces w on w.id = ws
     where m.workspace_id = ws and m.user_id = auth.uid() and m.status = 'active'
       and public.feature_effective_in(w.feature_flags, 'customRoles')
       and perm = any(public.member_custom_permissions(m.id)))
  or exists (
    select 1 from public.members m join public.workspaces w on w.id = ws
    where m.workspace_id = ws and m.user_id = auth.uid() and m.status = 'active'
      and ( m.is_owner
        or (m.co_owner = 'active' and (case when w.role_permissions ? 'co_owner' then w.role_permissions->'co_owner' ? perm
                                                else perm = any(public.role_default_permissions('co_owner')) end))
        or (m.is_admin and (
             (case when w.role_permissions ? 'admin' then w.role_permissions->'admin' ? perm
                   else perm = any(public.role_default_permissions('admin')) end)
             or (perm = 'issueInvoices' and public.feature_effective_in(w.feature_flags, 'adminInvoicing'))))
        or (not m.is_admin and not m.is_owner and m.co_owner <> 'active' and w.role_permissions ? 'member' and w.role_permissions->'member' ? perm)));
$function$;
revoke execute on function public.has_permission_raw(uuid, text) from public, anon;

-- The same for the member [p_member_id]: its body is has_permission_raw's, keyed by member.
-- restates 1097
create or replace function public.member_permission_raw(p_member_id uuid, perm text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.members m join public.workspaces w on w.id = m.workspace_id
     where m.id = p_member_id and m.status = 'active'
       and public.feature_effective_in(w.feature_flags, 'customRoles')
       and perm = any(public.member_custom_permissions(m.id)))
  or exists (
    select 1 from public.members m join public.workspaces w on w.id = m.workspace_id
    where m.id = p_member_id and m.status = 'active'
      and ( m.is_owner
        or (m.co_owner = 'active' and (case when w.role_permissions ? 'co_owner' then w.role_permissions->'co_owner' ? perm
                                                else perm = any(public.role_default_permissions('co_owner')) end))
        or (m.is_admin and (
             (case when w.role_permissions ? 'admin' then w.role_permissions->'admin' ? perm
                   else perm = any(public.role_default_permissions('admin')) end)
             or (perm = 'issueInvoices' and public.feature_effective_in(w.feature_flags, 'adminInvoicing'))))
        or (not m.is_admin and not m.is_owner and m.co_owner <> 'active' and w.role_permissions ? 'member' and w.role_permissions->'member' ? perm)));
$function$;
revoke execute on function public.member_permission_raw(uuid, text) from public, anon, authenticated;

-- Whether the role [p_role] itself holds [perm] in [ws], whoever has it.
-- restates 0185
create or replace function public.role_holds(ws uuid, p_role text, perm text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case p_role
    when 'owner' then true
    when 'co_owner' then (case when w.role_permissions ? 'co_owner' then w.role_permissions->'co_owner' ? perm
                               else perm = any(public.role_default_permissions('co_owner')) end)
    when 'admin' then (case when w.role_permissions ? 'admin' then w.role_permissions->'admin' ? perm
                            else perm = any(public.role_default_permissions('admin')) end)
    else (w.role_permissions ? 'member' and w.role_permissions->'member' ? perm) end
  from public.workspaces w where w.id = ws;
$function$;
revoke execute on function public.role_holds(uuid, text, text) from public, anon, authenticated;

-- ── one right switched ──────────────────────────────────────────────────────────────────────────────────────────────
-- Switches one right of a role, by whoever manages the roles.
-- restates 0195
create or replace function public.set_role_permission(p_workspace_id uuid, p_role text, p_permission text, p_enabled boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_next jsonb;
begin
  if not public.has_permission(p_workspace_id, 'manageRoles') then
    raise exception 'only role managers may edit permissions' using errcode = 'DKN01';
  end if;
  if p_role not in ('co_owner','admin','member') then
    raise exception 'unknown role' using errcode = 'DKN02', detail = 'role';
  end if;
  if not (p_permission = any(public.role_permission_catalog())) then
    raise exception 'unknown permission %', p_permission using errcode = 'DKN02', detail = 'permission';
  end if;

  -- The read and the write are ONE statement against the live row, so a
  -- concurrent flip of a DIFFERENT permission survives this one. A role
  -- nothing is stored for starts from its usual rights.
  update public.workspaces w
     set role_permissions = jsonb_set(
           coalesce(w.role_permissions, '{}'::jsonb),
           array[p_role],
           coalesce((
             select jsonb_agg(value order by value)
               from (
                 select value
                   from jsonb_array_elements_text(
                          coalesce(w.role_permissions->p_role, to_jsonb(public.role_default_permissions(p_role))))
                  where value <> p_permission
                 union
                 select p_permission where p_enabled
               ) t(value)
           ), '[]'::jsonb),
           true)
   where w.id = p_workspace_id
  returning w.role_permissions into v_next;
  if v_next is null then raise exception 'unknown workspace' using errcode = 'DKN04'; end if;
  return v_next;
end $function$;
revoke execute on function public.set_role_permission(uuid, text, text, boolean) from public, anon;

-- The same switch once a request for it was accepted: whoever decides need not manage the roles.
-- restates 0206
create or replace function public.apply_role_permission_delta(p_workspace_id uuid, p_role text, p_permission text, p_enabled boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_next jsonb;
begin
  if p_role not in ('co_owner','admin','member') then raise exception 'unknown role' using errcode = 'DKN02', detail = 'role'; end if;
  if not (p_permission = any(public.role_permission_catalog())) then raise exception 'unknown permission %', p_permission using errcode = 'DKN02', detail = 'permission'; end if;
  update public.workspaces w set role_permissions = jsonb_set(coalesce(w.role_permissions,'{}'::jsonb), array[p_role],
    coalesce((select jsonb_agg(value order by value) from (
      select value from jsonb_array_elements_text(coalesce(w.role_permissions->p_role, to_jsonb(public.role_default_permissions(p_role)))) where value <> p_permission
      union select p_permission where p_enabled) t(value)), '[]'::jsonb), true)
  where w.id = p_workspace_id returning w.role_permissions into v_next;
  if v_next is null then raise exception 'unknown workspace' using errcode = 'DKN04'; end if;
  return v_next;
end; $function$;
revoke execute on function public.apply_role_permission_delta(uuid, text, text, boolean) from public, anon, authenticated;

select public.set_deskilo_schema_version(1305);
