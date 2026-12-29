-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (new keys in the payload of an entry the apps show by its type alone; the page of a role's rights may be answered that a change
-- waits, and an app that does not ask for that answer sees the role as it was until somebody agreed)
--
-- What a role may do is changed in one way, whichever page, import or assistant asks for it. Rights that come are judged by one
-- rule, when they are asked for and again when somebody else agreed; rights that go are free. Every change leaves one entry
-- "matrix_change" with what came, what went, before and after, for the base roles and for the roles of the business alike, and a
-- business that asks for a second person is asked for both. An older entry stays as it was written.

-- ── 1. the rule ──────────────────────────────────────────────────────────
-- Which of the rights [p_added] the member [p_giver] may not hand on; empty when they may hand on all of them. An owner and an
-- active co-owner hand on every right, anybody else what they hold, and never the right to manage roles.
create or replace function public.rights_not_handed_on(p_giver uuid, p_added text[])
returns text[] language sql stable security definer set search_path = public as $fn$
  select coalesce(array_agg(a.perm order by a.perm collate "C"), '{}'::text[])
    from (select distinct unnest(p_added) as perm) a
   where not exists (select 1 from public.members g
                      where g.id = p_giver and g.status = 'active'
                        and (g.is_owner or g.co_owner = 'active'
                             or (a.perm <> 'manageRoles' and public.member_has_permission(g.id, a.perm))));
$fn$;
revoke execute on function public.rights_not_handed_on(uuid, text[]) from public, anon, authenticated;

-- Refuses rights the giver may not hand on and names them. [p_agreed] is true when a change that waited is about to be made:
-- whoever agrees reads then that it is the person who asked who may no longer do it.
create or replace function public.require_rights_handed_on(p_giver uuid, p_added text[], p_agreed boolean default false)
returns void language plpgsql stable security definer set search_path = public as $fn$
declare
  v_held_back text[] := public.rights_not_handed_on(p_giver, p_added);
begin
  if cardinality(v_held_back) = 0 then return; end if;
  if p_agreed then
    raise exception 'whoever asked for this change may no longer make it' using errcode = 'DK409',
      detail = jsonb_build_object('reason', 'asker_may_no_longer', 'rights', to_jsonb(v_held_back))::text;
  end if;
  perform public.refuse('DKN01', jsonb_build_object('reason', 'rights_not_handed_on', 'rights', to_jsonb(v_held_back)),
    'only what one holds can be handed on');
end
$fn$;
revoke execute on function public.require_rights_handed_on(uuid, text[], boolean) from public, anon, authenticated;

-- The rights the person signed in may hand on in the business [p_workspace_id], for the page of a role: none for somebody who
-- does not manage the roles.
create or replace function public.role_rights_i_may_give(p_workspace_id uuid)
returns text[] language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := (public.my_active_member(p_workspace_id)).id;
  v_held_back text[];
begin
  if not public.member_has_permission(v_me, 'manageRoles') then return '{}'; end if;
  v_held_back := public.rights_not_handed_on(v_me, public.role_permission_catalog());
  return array(select p from unnest(public.role_permission_catalog()) p where p <> all (v_held_back) order by p collate "C");
end
$fn$;
revoke execute on function public.role_rights_i_may_give(uuid) from public, anon;
grant execute on function public.role_rights_i_may_give(uuid) to authenticated;

-- Whether a member may give the role [p_role] to somebody: they manage the roles, the role is in use, and they may hand on
-- every right it carries.
-- restates 0355 from the snapshot
create or replace function public.member_may_give_role(p_giver uuid, p_role public.workspace_roles)
returns boolean language plpgsql stable security definer set search_path = public as $fn$
declare
  v_giver public.members;
begin
  select * into v_giver from public.members where id = p_giver;
  if v_giver.id is null or v_giver.status <> 'active'
     or v_giver.workspace_id <> p_role.workspace_id then
    return false;
  end if;
  if p_role.builtin or not p_role.active then return false; end if;
  if not public.feature_effective(p_role.workspace_id, 'customRoles') then
    return false;
  end if;
  if not public.member_has_permission(p_giver, 'manageRoles') then
    return false;
  end if;
  return cardinality(public.rights_not_handed_on(p_giver, p_role.permissions)) = 0;
end
$fn$;
revoke execute on function public.member_may_give_role(uuid, public.workspace_roles) from public, anon, authenticated;

-- Gives a role to a member or takes it back, and records it when something changed.
-- restates 0348 from the snapshot, which carries what 0356 and 0655 changed since
create or replace function public.assign_workspace_role(p_member_id uuid, p_role_id uuid, p_assign boolean default true)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_subject public.members;
  v_role public.workspace_roles;
  v_actor uuid;
  v_held_back text[];
begin
  select * into v_subject from public.members m where m.id = p_member_id;
  if v_subject.id is null then raise exception 'unknown member' using errcode = 'DKN02', detail = 'member'; end if;
  select * into v_role from public.workspace_roles r where r.id = p_role_id;
  if v_role.id is null or v_role.workspace_id <> v_subject.workspace_id then
    raise exception 'that role belongs to another workspace' using errcode = 'DKN02', detail = 'role';
  end if;
  -- The Administrator goes through the validation quorum, as the member
  -- page always did: request_role_change asks for the owner, refuses
  -- the owner as a target and a change that changes nothing.
  if v_role.builtin then
    if v_subject.user_id = auth.uid() then
      raise exception 'a role is never assigned to yourself' using errcode = 'DKN01';
    end if;
    perform public.request_role_change(v_subject.workspace_id, v_subject.id, p_assign);
    return;
  end if;
  if auth.uid() is null
     or not public.has_permission(v_subject.workspace_id, 'manageRoles') then
    raise exception 'only someone who manages the roles may assign one' using errcode = 'DKN01';
  end if;
  if v_subject.user_id = auth.uid() then
    raise exception 'a role is never assigned to yourself' using errcode = 'DKN01';
  end if;
  if not public.feature_operation_allowed(v_subject.workspace_id, 'customRoles',
       case when p_assign then 'accept_new' else 'service_existing' end) then
    raise exception 'custom roles are off in this workspace' using errcode = 'DKG01', detail = '{"feature": "customRoles"}';
  end if;

  select m.id into v_actor from public.members m
   where m.workspace_id = v_subject.workspace_id and m.user_id = auth.uid()
     and m.status = 'active';
  -- taking a role back asks the same: what one could not give is not one's own to withdraw either
  v_held_back := public.rights_not_handed_on(v_actor, v_role.permissions);
  if 'manageRoles' = any (v_held_back) then
    raise exception 'only an owner gives a role that manages roles' using errcode = 'DKN01';
  elsif cardinality(v_held_back) > 0 then
    raise exception 'a role is given only by someone who holds what it gives' using errcode = 'DKN01';
  end if;

  if p_assign then
    if v_subject.is_kiosk or v_subject.status <> 'active' then
      raise exception 'this member cannot hold a role' using errcode = 'DKN02', detail = 'member';
    end if;
    if not v_role.active then
      raise exception 'that role was put aside' using errcode = 'DK409';
    end if;
  end if;

  if p_assign then
    insert into public.workspace_role_members (workspace_id, role_id, member_id)
    values (v_subject.workspace_id, p_role_id, p_member_id)
    on conflict (role_id, member_id) do nothing;
  else
    perform 1 from public.members where id = p_member_id for update;
    delete from public.workspace_role_members
     where role_id = p_role_id and member_id = p_member_id;
  end if;

  -- Only a change is recorded: giving a role somebody already holds, or
  -- taking back one they do not, writes nothing.
  if found then
    perform public.record_applied_event(
      v_subject.workspace_id, 'role_change', v_actor, v_subject.id,
      jsonb_build_object('role_key', v_role.key, 'role_id', v_role.id,
                         'role_names', v_role.names, 'assign', p_assign));
  end if;
end
$fn$;
revoke execute on function public.assign_workspace_role(uuid, uuid, boolean) from public, anon;

-- ── 2. what moves ────────────────────────────────────────────────────────
-- The rights [p_list] names, each once and in the order given; refuses anything but a list of texts.
create or replace function public.rights_in_form(p_list jsonb)
returns text[] language plpgsql immutable set search_path = public as $fn$
begin
  if p_list is null or jsonb_typeof(p_list) <> 'array' or jsonb_path_exists(p_list, 'strict $[*] ? (@.type() <> "string")') then
    raise exception 'the rights of a role are a list of names' using errcode = 'DKN02', detail = 'configuration';
  end if;
  return array(select x from jsonb_array_elements_text(p_list) with ordinality l(x, n) group by x order by min(n));
end
$fn$;
revoke execute on function public.rights_in_form(jsonb) from public, anon, authenticated;

-- The same for rights a person chose: one this server does not know is refused by name.
create or replace function public.known_rights(p_list jsonb)
returns text[] language plpgsql immutable set search_path = public as $fn$
declare
  v_rights text[] := public.rights_in_form(p_list);
  v_unknown text[] := public.rights_beyond(v_rights, public.role_permission_catalog());
begin
  if cardinality(v_unknown) > 0 then
    raise exception 'unknown permission %', v_unknown[1] using errcode = 'DKN02', detail = 'permission';
  end if;
  return v_rights;
end
$fn$;
revoke execute on function public.known_rights(jsonb) from public, anon, authenticated;

-- The matrix [p_matrix] of a setup, built again from what it says: a list of rights for each base role it names. A right this
-- server does not know is left out, since a setup may come from another version; any other form is refused.
create or replace function public.role_matrix_in_form(p_matrix jsonb)
returns jsonb language plpgsql immutable set search_path = public as $fn$
begin
  if p_matrix is null or jsonb_typeof(p_matrix) <> 'object' then
    raise exception 'the rights of the roles are a list for each role' using errcode = 'DKN02', detail = 'configuration';
  end if;
  if p_matrix - array['co_owner', 'admin', 'member'] <> '{}'::jsonb then
    raise exception 'unknown role' using errcode = 'DKN02', detail = 'role';
  end if;
  return (select coalesce(jsonb_object_agg(r.key, to_jsonb(array(
            select x from unnest(public.rights_in_form(r.value)) with ordinality l(x, n) where x = any (public.role_permission_catalog()) order by n))), '{}'::jsonb)
            from jsonb_each(p_matrix) r);
end
$fn$;
revoke execute on function public.role_matrix_in_form(jsonb) from public, anon, authenticated;

-- What the base role [p_role] may do in the matrix [p_matrix]: the list kept for it, or its usual rights where none is kept.
create or replace function public.role_rights_in(p_matrix jsonb, p_role text)
returns text[] language sql immutable set search_path = public as $fn$
  select case when not coalesce(p_matrix, '{}'::jsonb) ? p_role then public.role_default_permissions(p_role)
              when jsonb_typeof(p_matrix -> p_role) = 'array' then array(select jsonb_array_elements_text(p_matrix -> p_role))
              else '{}'::text[] end;
$fn$;
revoke execute on function public.role_rights_in(jsonb, text) from public, anon, authenticated;

-- The rights that stand in [p_these] and not in [p_those], each once and in one order.
create or replace function public.rights_beyond(p_these text[], p_those text[])
returns text[] language sql immutable set search_path = public as $fn$
  select array(select distinct x collate "C" from unnest(p_these) x where x <> all (coalesce(p_those, '{}'::text[])) order by 1);
$fn$;
revoke execute on function public.rights_beyond(text[], text[]) from public, anon, authenticated;

-- Keeps a change of rights that waits for a second person and answers its number. The same change asked for again by the same
-- person is the one that waits already; [p_apart] names the keys that may differ between the two.
create or replace function public.role_change_waits(p_workspace_id uuid, p_actor uuid, p_payload jsonb, p_apart text[])
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_apart text[] := p_apart || array['validation_stage', 'holders'];
  v_id uuid;
begin
  select e.id into v_id from public.events e
   where e.workspace_id = p_workspace_id and e.type = 'matrix_change' and e.status = 'pending'
     and e.actor_member_id = p_actor and e.payload - v_apart = p_payload - v_apart
   limit 1;
  if v_id is null then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (p_workspace_id, 'matrix_change', 'submitted', p_actor, p_actor, p_payload, 'pending')
    returning id into v_id;
  end if;
  return v_id;
end
$fn$;
revoke execute on function public.role_change_waits(uuid, uuid, jsonb, text[]) from public, anon, authenticated;

-- Whether a change of rights waits for a second person here. A setup brought into a business that is being created by the same
-- act waits for nobody: there is no second person yet, and nothing was allowed before.
create or replace function public.role_change_needs_second(p_workspace_id uuid, p_import boolean)
returns boolean language sql stable security definer set search_path = public as $fn$
  select public.validation_requires(p_workspace_id, 'matrix_change', 0)
     and not (p_import and exists (select 1 from public.workspaces w where w.id = p_workspace_id and w.created_at = now()));
$fn$;
revoke execute on function public.role_change_needs_second(uuid, boolean) from public, anon, authenticated;

-- ── 3. a base role ───────────────────────────────────────────────────────
-- Changes the rights of the base role [p_role] to [p_after], or lets the change wait, and leaves one entry; nothing when nothing
-- changes. [p_permission] names the right when one right was switched: it is then added to or taken from the role as it stands when
-- it is applied. With [p_import] the caller has judged the whole matrix and writes it itself.
create or replace function public.base_role_change(
  p_workspace_id uuid, p_actor uuid, p_role text, p_after text[], p_permission text default null, p_import boolean default false)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_matrix jsonb;
  v_now text[];
  v_added text[];
  v_removed text[];
  v_payload jsonb;
begin
  select role_permissions into v_matrix from public.workspaces where id = p_workspace_id for no key update;
  v_now := public.role_rights_in(v_matrix, p_role);
  v_added := public.rights_beyond(p_after, v_now);
  v_removed := public.rights_beyond(v_now, p_after);
  if cardinality(v_added) + cardinality(v_removed) = 0 then return jsonb_build_object('pending', false); end if;
  if not p_import then perform public.require_rights_handed_on(p_actor, v_added); end if;

  v_payload := jsonb_build_object('role', p_role, 'before', coalesce(v_matrix -> p_role, 'null'::jsonb),
      'added', to_jsonb(v_added), 'removed', to_jsonb(v_removed))
    || case when p_permission is null then jsonb_build_object('after', to_jsonb(p_after))
            else jsonb_build_object('permission', p_permission, 'enabled', cardinality(v_added) > 0) end;
  if public.role_change_needs_second(p_workspace_id, p_import) then
    return jsonb_build_object('pending', true, 'event_id', public.role_change_waits(p_workspace_id, p_actor, v_payload,
      case when p_permission is null then '{}'::text[] else array['before'] end));
  end if;
  if p_import then
    null;
  elsif p_permission is null then
    perform public.set_role_permissions(p_workspace_id, p_role, p_after);
  else
    perform public.set_role_permission(p_workspace_id, p_role, p_permission, cardinality(v_added) > 0);
  end if;
  perform public.record_applied_event(p_workspace_id, 'matrix_change', p_actor, p_actor, v_payload);
  return jsonb_build_object('pending', false);
end
$fn$;
revoke execute on function public.base_role_change(uuid, uuid, text, text[], text, boolean) from public, anon, authenticated;

-- Switches one right of a base role on or off, for somebody who manages the roles.
-- restates 0198 from the snapshot
create or replace function public.request_matrix_permission(p_workspace_id uuid, p_role text, p_permission text, p_enabled boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
  v_now text[];
  v_right text[];
begin
  v_actor := public.my_active_member(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'manageRoles') then
    raise exception 'only role managers may edit permissions' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'roleManagement');
  if p_role is null or p_role not in ('co_owner', 'admin', 'member') then
    raise exception 'unknown role' using errcode = 'DKN02', detail = 'role';
  end if;
  v_right := public.known_rights(jsonb_build_array(p_permission));
  select public.role_rights_in(role_permissions, p_role) into v_now
    from public.workspaces where id = p_workspace_id for no key update;
  return public.base_role_change(p_workspace_id, v_actor.id, p_role,
    array_remove(v_now, p_permission) || case when p_enabled then v_right else '{}'::text[] end, p_permission);
end
$fn$;
revoke execute on function public.request_matrix_permission(uuid, text, text, boolean) from public, anon;

-- Replaces everything a base role may do, for somebody who manages the roles.
-- restates 0181 from the snapshot
create or replace function public.request_matrix_change(p_workspace_id uuid, p_role text, p_permissions text[])
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_actor public.members;
begin
  v_actor := public.my_active_member(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'manageRoles') then
    raise exception 'only role managers may edit permissions' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'roleManagement');
  -- asked here too, so that a change that waits is one that can be made
  if p_role is null or p_role not in ('co_owner', 'admin', 'member') then raise exception 'unknown role' using errcode = 'DKN02', detail = 'role'; end if;
  return public.base_role_change(p_workspace_id, v_actor.id, p_role, public.known_rights(to_jsonb(coalesce(p_permissions, '{}'::text[]))));
end
$fn$;
revoke execute on function public.request_matrix_change(uuid, text, text[]) from public, anon;

-- What becomes of the matrix [p_current] when the setup carries [p_incoming]: kept when it carries none, else the incoming one in
-- its own form, for somebody who manages the roles and may hand on every right that comes with it.
-- restates 0255 from the snapshot
create or replace function public.guarded_role_permissions(p_workspace_id uuid, p_incoming jsonb, p_current jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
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
$fn$;
revoke execute on function public.guarded_role_permissions(uuid, jsonb, jsonb) from public, anon;

-- Brings in the matrix of a setup: one entry for each base role it changes. A role whose change waits for a second person keeps
-- what it had until then. Answers what did not arrive: a right this server does not know, and the roles that wait.
create or replace function public.role_matrix_import(p_workspace_id uuid, p_incoming jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_current jsonb;
  v_next jsonb;
  v_actor uuid;
  v_role text;
  v_left jsonb;
begin
  select role_permissions into v_current from public.workspaces where id = p_workspace_id for no key update;
  v_next := public.guarded_role_permissions(p_workspace_id, p_incoming, v_current);
  select coalesce(jsonb_agg(jsonb_build_object('entity', 'roles', 'code', 'unknown_here', 'name', x, 'field', r.key) order by r.key, x), '[]'::jsonb) into v_left
    from jsonb_each(p_incoming) r, unnest(public.rights_beyond(public.rights_in_form(r.value), public.role_permission_catalog())) x;
  if v_next is not distinct from v_current then return v_left; end if;
  v_actor := (public.my_active_member(p_workspace_id)).id;
  foreach v_role in array array['co_owner', 'admin', 'member'] loop
    if (public.base_role_change(p_workspace_id, v_actor, v_role, public.role_rights_in(v_next, v_role), null, true) ->> 'pending')::boolean then
      v_next := (v_next - v_role) || case when v_current ? v_role then jsonb_build_object(v_role, v_current -> v_role) else '{}'::jsonb end;
      v_left := v_left || jsonb_build_object('entity', 'roles', 'code', 'waits', 'field', v_role);
    end if;
  end loop;
  update public.workspaces set role_permissions = v_next where id = p_workspace_id;
  return v_left;
end
$fn$;
revoke execute on function public.role_matrix_import(uuid, jsonb) from public, anon, authenticated;

-- ── 4. a role of the business ────────────────────────────────────────────
-- Defines or changes the role [p_key] of the business and answers whether the change waits, with the role's number. Its name and its
-- place in the list are kept at once; what it may do and whether it is in use are a change of rights: judged, recorded once, and
-- waiting where the business asks for a second person. A new role that waits is not there until somebody agreed.
create or replace function public.own_role_change(
  p_workspace_id uuid, p_actor uuid, p_key text, p_permissions text[], p_names jsonb, p_sort_order integer, p_active boolean, p_import boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_now public.workspace_roles;
  v_added text[];
  v_removed text[];
  v_id uuid;
  v_payload jsonb;
  v_event uuid;
begin
  -- one change of a role at a time, a new key included
  perform 1 from public.workspaces where id = p_workspace_id for no key update;
  select * into v_now from public.workspace_roles r where r.workspace_id = p_workspace_id and r.key = p_key;
  v_id := coalesce(v_now.id, gen_random_uuid());
  v_added := public.rights_beyond(p_permissions, v_now.permissions);
  v_removed := public.rights_beyond(v_now.permissions, p_permissions);

  if cardinality(v_added) + cardinality(v_removed) > 0 or (v_now.id is not null and v_now.active <> p_active) then
    -- a role that comes back into use hands on everything it carries
    perform public.require_rights_handed_on(p_actor,
      case when p_active and v_now.id is not null and not v_now.active then p_permissions else v_added end);
    v_payload := jsonb_build_object('role', p_key, 'role_key', p_key, 'role_id', v_id, 'role_names', p_names,
      'added', to_jsonb(v_added), 'removed', to_jsonb(v_removed),
      'before', case when v_now.id is not null then to_jsonb(public.rights_beyond(v_now.permissions, '{}')) end,
      'after', to_jsonb(public.rights_beyond(p_permissions, '{}')),
      'active_before', v_now.active, 'active_after', p_active,
      'holders', (select count(*) from public.workspace_role_members h join public.members m on m.id = h.member_id and m.status = 'active'
                   where h.role_id = v_now.id));
    if v_now.id is null then v_payload := v_payload || jsonb_build_object('sort_order', p_sort_order); end if;
    if public.role_change_needs_second(p_workspace_id, p_import) then
      v_event := public.role_change_waits(p_workspace_id, p_actor, v_payload, array['role_id', 'role_names', 'sort_order']);
      update public.workspace_roles set names = p_names, sort_order = p_sort_order where id = v_now.id;
      return jsonb_build_object('pending', true, 'event_id', v_event,
        'role_id', (select e.payload -> 'role_id' from public.events e where e.id = v_event));
    end if;
    perform public.record_applied_event(p_workspace_id, 'matrix_change', p_actor, p_actor, v_payload);
  end if;

  insert into public.workspace_roles (id, workspace_id, key, permissions, names, sort_order, active)
  values (v_id, p_workspace_id, p_key, p_permissions, p_names, p_sort_order, p_active)
  on conflict (workspace_id, key) do update
    set permissions = excluded.permissions, names = excluded.names,
        sort_order = excluded.sort_order, active = excluded.active;
  return jsonb_build_object('pending', false, 'role_id', v_id);
end
$fn$;
revoke execute on function public.own_role_change(uuid, uuid, text, text[], jsonb, integer, boolean, boolean) from public, anon, authenticated;

-- Defines or changes a role of the business, for an owner, and answers whether that waits for a second person.
create or replace function public.request_workspace_role(
  p_workspace_id uuid, p_key text, p_permissions text[], p_names jsonb default '{}'::jsonb, p_sort_order integer default 0, p_active boolean default true)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_rights text[];
  v_locale text;
begin
  if auth.uid() is null or not public.is_owner_of(p_workspace_id) then
    raise exception 'only an owner defines the roles of a workspace' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'customRoles') then
    raise exception 'custom roles are off in this workspace' using errcode = 'DKG01', detail = '{"feature": "customRoles"}';
  end if;
  if p_key !~ '^[a-z][a-z0-9_]{1,30}$' then
    raise exception 'a role key is lower-case letters, digits and underscores' using errcode = 'DKN02', detail = 'role_key';
  end if;
  if p_key in ('owner', 'co_owner', 'admin', 'member') then
    raise exception 'the built-in roles are not redefined here' using errcode = 'DKN02', detail = 'role_key';
  end if;
  v_rights := public.known_rights(to_jsonb(coalesce(p_permissions, '{}'::text[])));
  for v_locale in select jsonb_object_keys(coalesce(p_names, '{}'::jsonb)) loop
    if v_locale not in ('en','fr','de','es','it') then
      raise exception 'unsupported locale %', v_locale using errcode = 'DKN02', detail = 'role_names';
    end if;
    if jsonb_typeof(p_names->v_locale) <> 'string'
       or btrim(p_names->>v_locale) = '' then
      raise exception 'the name for % is empty', v_locale using errcode = 'DKN02', detail = 'role_names';
    end if;
  end loop;
  return public.own_role_change(p_workspace_id, (public.my_active_member(p_workspace_id)).id, p_key,
    v_rights, coalesce(p_names, '{}'::jsonb), coalesce(p_sort_order, 0), coalesce(p_active, true), false);
end
$fn$;
revoke execute on function public.request_workspace_role(uuid, text, text[], jsonb, integer, boolean) from public, anon;
grant execute on function public.request_workspace_role(uuid, text, text[], jsonb, integer, boolean) to authenticated;

-- The same for an app that asks for the role's number alone. It reads the role as it was until somebody agreed.
-- restates 0247 from the snapshot
create or replace function public.set_workspace_role(
  p_workspace_id uuid, p_key text, p_permissions text[], p_names jsonb default '{}'::jsonb, p_sort_order integer default 0, p_active boolean default true)
returns uuid language sql security definer set search_path = public as $fn$
  select (public.request_workspace_role(p_workspace_id, p_key, p_permissions, p_names, p_sort_order, p_active) ->> 'role_id')::uuid;
$fn$;
revoke execute on function public.set_workspace_role(uuid, text, text[], jsonb, integer, boolean) from public, anon;

-- Brings in the roles of a setup, for an owner when one of them differs; one entry for each role whose rights change. A mirrored setup
-- puts aside the roles it does not name. Answers the roles whose change waits for a second person.
drop function public.workspace_roles_import(uuid, jsonb, text);
create function public.workspace_roles_import(p_workspace_id uuid, p_roles jsonb, p_mode text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  e jsonb;
  v_rights text[];
  v_left jsonb := '[]';
  v_changes boolean := false;
  v_current public.workspace_roles;
  v_actor uuid;
begin
  if p_roles is null then return v_left; end if;

  for e in select jsonb_array_elements(p_roles) loop
    if e->>'key' in ('owner', 'co_owner', 'admin', 'member') then
      raise exception 'the built-in roles are not redefined here' using errcode = 'DKN02', detail = 'role_key';
    end if;
    v_rights := public.known_rights(case when e ? 'permissions' then e->'permissions' else '[]'::jsonb end);

    select * into v_current from public.workspace_roles r
     where r.workspace_id = p_workspace_id and r.key = e->>'key';

    if not found then
      v_changes := true;
    elsif v_current.permissions is distinct from v_rights
       or v_current.names is distinct from coalesce(e->'names', '{}'::jsonb)
       or v_current.sort_order is distinct from coalesce((e->>'sort_order')::int, 0)
       or v_current.active is distinct from coalesce((e->>'active')::boolean, true)
    then
      v_changes := true;
    end if;
  end loop;

  if p_mode = 'mirror' and exists (
       select 1 from public.workspace_roles r
        where r.workspace_id = p_workspace_id
          and r.active
          and not r.builtin
          and r.key <> 'personal_data_admin'
          and not exists (select 1 from jsonb_array_elements(p_roles) e2
                           where e2.value->>'key' = r.key))
  then
    v_changes := true;
  end if;

  if v_changes and (auth.uid() is null or not public.is_owner_of(p_workspace_id)) then
    raise exception 'only an owner defines the roles of a workspace' using errcode = 'DKN01';
  end if;

  if not v_changes then return v_left; end if;
  v_actor := (public.my_active_member(p_workspace_id)).id;

  for e in select jsonb_array_elements(p_roles) loop
    if (public.own_role_change(p_workspace_id, v_actor, e->>'key',
          public.known_rights(case when e ? 'permissions' then e->'permissions' else '[]'::jsonb end),
          coalesce(e->'names', '{}'::jsonb), coalesce((e->>'sort_order')::int, 0), coalesce((e->>'active')::boolean, true), true)
          ->> 'pending')::boolean then
      v_left := v_left || jsonb_build_object('entity', 'workspace_roles', 'code', 'waits', 'name', e->>'key');
    end if;
  end loop;

  if p_mode = 'mirror' then
    for v_current in select * from public.workspace_roles r
                      where r.workspace_id = p_workspace_id and r.active and not r.builtin and r.key <> 'personal_data_admin'
                        and not exists (select 1 from jsonb_array_elements(p_roles) x where x.value->>'key' = r.key)
                      order by r.key loop
      if (public.own_role_change(p_workspace_id, v_actor, v_current.key, v_current.permissions, v_current.names,
            v_current.sort_order, false, true) ->> 'pending')::boolean then
        v_left := v_left || jsonb_build_object('entity', 'workspace_roles', 'code', 'waits', 'name', v_current.key);
      end if;
    end loop;
  end if;
  return v_left;
end
$fn$;
revoke execute on function public.workspace_roles_import(uuid, jsonb, text) from public, anon, authenticated;

-- ── 5. a change that waited ──────────────────────────────────────────────
-- Makes the change of rights [p_event] somebody else agreed to. It is refused, and stays as it waits, when whoever asked may no
-- longer make it, or when the role is no longer what it was: a whole list would undo what happened in between. One switched
-- right is added to, or taken from, the role as it stands now, so it undoes nothing.
create or replace function public.role_rights_decided(p_event public.events)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_asked jsonb := p_event.payload;
  v_own boolean := v_asked ? 'role_key';
  v_giver public.members;
  v_matrix jsonb;
  v_now text[];
  v_role public.workspace_roles;
  v_after text[];
begin
  select role_permissions into v_matrix from public.workspaces where id = p_event.workspace_id for no key update;
  select * into v_giver from public.members where id = p_event.actor_member_id and status = 'active';
  if v_giver.id is null
     or not (case when v_own then v_giver.is_owner or v_giver.co_owner = 'active'
                  else public.member_has_permission(v_giver.id, 'manageRoles') end) then
    raise exception 'whoever asked for this change may no longer make it'
      using errcode = 'DK409', detail = '{"reason": "asker_may_no_longer", "rights": []}';
  end if;

  if not v_own and (v_asked ->> 'role' in ('co_owner', 'admin', 'member')) is not true then
    raise exception 'unknown role' using errcode = 'DKN02', detail = 'role';
  end if;
  if v_asked ? 'permission' then
    perform public.known_rights(jsonb_build_array(v_asked -> 'permission'));
    if (v_asked ->> 'enabled')::boolean and not (v_asked ->> 'permission') = any (public.role_rights_in(v_matrix, v_asked ->> 'role')) then
      perform public.require_rights_handed_on(v_giver.id, array[v_asked ->> 'permission'], true);
    end if;
    perform public.apply_role_permission_delta(p_event.workspace_id, v_asked ->> 'role', v_asked ->> 'permission', (v_asked ->> 'enabled')::boolean);
    return;
  end if;

  v_after := public.known_rights(v_asked -> 'after');
  if v_own then
    select * into v_role from public.workspace_roles r where r.workspace_id = p_event.workspace_id and r.key = v_asked ->> 'role_key';
    if (v_role.id is null) <> (jsonb_typeof(v_asked -> 'before') = 'null')
       or v_role.active is distinct from (v_asked ->> 'active_before')::boolean
       or (v_role.id is not null and to_jsonb(public.rights_beyond(v_role.permissions, '{}')) <> v_asked -> 'before') then
      raise exception 'the role changed since this was asked for' using errcode = 'DK409', detail = '{"reason": "role_changed"}';
    end if;
    perform public.require_rights_handed_on(v_giver.id,
      case when v_role.active is false and (v_asked ->> 'active_after')::boolean then v_after
           else public.rights_beyond(v_after, v_role.permissions) end, true);
    if v_role.id is null then
      insert into public.workspace_roles (id, workspace_id, key, permissions, names, sort_order, active)
      values ((v_asked ->> 'role_id')::uuid, p_event.workspace_id, v_asked ->> 'role_key', v_after, v_asked -> 'role_names',
              (v_asked ->> 'sort_order')::integer, (v_asked ->> 'active_after')::boolean);
    else
      update public.workspace_roles set permissions = v_after, active = (v_asked ->> 'active_after')::boolean where id = v_role.id;
    end if;
    return;
  end if;

  v_now := public.role_rights_in(v_matrix, v_asked ->> 'role');
  -- 'before' is the list that was kept, or null while the role had its usual rights
  if v_asked ? 'before' and public.rights_beyond(v_now, '{}') <> public.rights_beyond(
       public.role_rights_in(case when jsonb_typeof(v_asked -> 'before') = 'null' then '{}'::jsonb
                                  else jsonb_build_object(v_asked ->> 'role', v_asked -> 'before') end, v_asked ->> 'role'), '{}') then
    raise exception 'the role changed since this was asked for' using errcode = 'DK409', detail = '{"reason": "role_changed"}';
  end if;
  perform public.require_rights_handed_on(v_giver.id, public.rights_beyond(v_after, v_now), true);
  update public.workspaces
     set role_permissions = jsonb_set(coalesce(role_permissions, '{}'::jsonb), array[v_asked ->> 'role'], to_jsonb(v_after))
   where id = p_event.workspace_id;
end
$fn$;
revoke execute on function public.role_rights_decided(public.events) from public, anon, authenticated;

create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) loop
    if length(v) - length(replace(v, p_pairs[i][1], '')) <> length(p_pairs[i][1]) then
      raise exception '%: anchor % is not there exactly once', p_function, i using errcode = 'DK409';
    end if;
    v := replace(v, p_pairs[i][1], p_pairs[i][2]);
  end loop;
  execute v;
end
$fn$;
select pg_temp.patch('public.apply_validated_decision_0181()', array[array[
$a$      if new.payload ? 'permission' then
        perform public.apply_role_permission_delta(new.workspace_id, new.payload->>'role',
                  new.payload->>'permission', (new.payload->>'enabled')::boolean);
      else
        select array_agg(x) into v_perms from jsonb_array_elements_text(new.payload->'after') x;
        update public.workspaces set role_permissions = jsonb_set(coalesce(role_permissions, '{}'::jsonb), array[new.payload->>'role'], coalesce(to_jsonb(v_perms), '[]'::jsonb)) where id = new.workspace_id;
      end if;$a$,
$a$      perform public.role_rights_decided(new);$a$]]);
-- the matrix is brought in beside the roles of the business, so that each change is recorded and can wait
select pg_temp.patch('public.import_workspace_configuration(uuid, jsonb, text)', array[
  array[$a$    role_permissions = case when v_ws ? 'role_permissions' then public.guarded_role_permissions(p_workspace_id, v_ws->'role_permissions', w.role_permissions) else w.role_permissions end,
$a$, ''],
  array[$a$  if v_t ? 'workspace_roles' then
    perform public.workspace_roles_import(
      p_workspace_id, v_t->'workspace_roles', p_mode);
  end if;
$a$, $a$  if v_ws ? 'role_permissions' then
    v_fence := jsonb_set(v_fence, '{refused}', (v_fence->'refused') || public.role_matrix_import(p_workspace_id, v_ws->'role_permissions'));
  end if;
  if v_t ? 'workspace_roles' then
    v_fence := jsonb_set(v_fence, '{refused}', (v_fence->'refused') || public.workspace_roles_import(p_workspace_id, v_t->'workspace_roles', p_mode));
  end if;
$a$]]);

-- ── 6. nobody writes the rights by hand ──────────────────────────────────
-- Which columns of a business its people may write themselves: the owner all but the rights of the roles, which change through the
-- functions above alone, and whoever holds a right the columns that belong to it.
-- restates 0361 from the snapshot
create or replace function public.workspaces_delegated_columns()
returns trigger language plpgsql set search_path = public as $fn$
declare
  v_changed text[];
  v_allowed text[] := '{}';
  v_col text;
begin
  if current_user = 'authenticated' and new.role_permissions is distinct from old.role_permissions then
    raise exception 'what a role may do is changed on the page of the roles' using errcode = 'DKN01';
  end if;
  if current_user <> 'authenticated' or public.is_owner_of(old.id) then
    return new;
  end if;
  select coalesce(array_agg(n.key), '{}') into v_changed
    from jsonb_each(to_jsonb(new)) n
    join jsonb_each(to_jsonb(old)) o on o.key = n.key
   where n.value is distinct from o.value
     and not (n.key = any(public.system_column_names()));
  if public.has_permission(old.id, 'workspaceSettings') then
    v_allowed := v_allowed || array['timezone', 'country_code', 'currency_code',
      'default_locale', 'invitation_template', 'invitation_templates',
      'address', 'whatsapp_group', 'desk_opacity', 'document_language_confirmed', 'paper'];
  end if;
  if public.has_permission(old.id, 'manageBilling') then
    v_allowed := v_allowed || array['subscription_vat_rate_id',
      'subscription_levels'];
  end if;
  if public.has_permission(old.id, 'manageIntegrations') then
    v_allowed := v_allowed || array['payment_instructions', 'whatsapp_group'];
  end if;
  foreach v_col in array v_changed loop
    if not (v_col = any(v_allowed)) then
      raise exception 'only the owner changes % of a workspace', v_col
        using errcode = 'DKN01';
    end if;
  end loop;
  return new;
end
$fn$;
revoke execute on function public.workspaces_delegated_columns() from public, anon, authenticated;

-- ── 7. the matrix has one form ───────────────────────────────────────────
-- A list of names for each base role that has one of its own. A matrix kept in another form is written as the rights it was read
-- as, so nobody's rights move: the names of an object, a single text as the one name it is, and nothing for anything else.
update public.workspaces w
   set role_permissions = (
         select coalesce(jsonb_object_agg(r, case jsonb_typeof(w.role_permissions -> r)
                  when 'array' then (select coalesce(jsonb_agg(x), '[]'::jsonb) from jsonb_array_elements(w.role_permissions -> r) x where jsonb_typeof(x) = 'string')
                  when 'object' then (select coalesce(jsonb_agg(k), '[]'::jsonb) from jsonb_object_keys(w.role_permissions -> r) k)
                  when 'string' then jsonb_build_array(w.role_permissions -> r)
                  else '[]'::jsonb end), '{}'::jsonb)
           from unnest(array['co_owner', 'admin', 'member']) r where w.role_permissions ? r)
 where jsonb_typeof(w.role_permissions) <> 'object'
    or w.role_permissions - array['co_owner', 'admin', 'member'] <> '{}'::jsonb
    or jsonb_path_exists(w.role_permissions, 'strict $.* ? (@.type() <> "array")')
    or jsonb_path_exists(w.role_permissions, 'strict $.*[*] ? (@.type() <> "string")', '{}', true);
alter table public.workspaces add constraint workspaces_role_permissions_form check (
  jsonb_typeof(role_permissions) = 'object'
  and role_permissions - array['co_owner', 'admin', 'member'] = '{}'::jsonb
  and not jsonb_path_exists(role_permissions, 'strict $.* ? (@.type() <> "array")')
  and not coalesce(jsonb_path_exists(role_permissions, 'strict $.*[*] ? (@.type() <> "string")', '{}', true), true));

select public.set_deskilo_schema_version(1521);
